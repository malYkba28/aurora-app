"""Chat con Rayito (RF08, RF09, RF10, RF34, RF43)."""

from datetime import date, datetime

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..cifrado import cifrar, descifrar
from ..config import get_settings
from ..db import get_db
from ..models import (
    MOTIVOS_REPORTE,
    ReporteRespuesta,
    Alerta,
    AlertaDestino,
    AplicacionCuestionario,
    Conversacion,
    Cuestionario,
    MensajeIA,
    UsoDiario,
    Usuario,
)
from ..rayito import ClienteIA, get_cliente_ia, prompt_rayito
from ..security import ahora_utc
from ..tamizaje import severidad
from .auth import calcular_edad, usuario_actual

router = APIRouter(prefix="/chat", tags=["Chat con Rayito"])

HISTORIAL_MAX = 20  # mensajes anteriores que se mandan a la IA como contexto


# ---------- Esquemas ----------

class ConversacionOut(BaseModel):
    id: int
    iniciada_en: datetime


class MensajeOut(BaseModel):
    id: int
    emisor: str
    texto: str
    creado_en: datetime


class MensajeIn(BaseModel):
    texto: str = Field(min_length=1, max_length=2000)


class LineaCrisis(BaseModel):
    nombre: str
    telefono: str | None


class Acciones(BaseModel):
    """Lo que la app debe mostrar después de la respuesta de Rayito."""
    mostrar_linea_crisis: bool = False
    linea_crisis: LineaCrisis | None = None
    sugerir_cita: bool = False
    preguntar_aviso_psicologo: bool = False
    mostrar_boton_emergencia: bool = False
    alerta_id: int | None = None


class RespuestaChat(BaseModel):
    mensaje_usuario: MensajeOut
    respuesta: MensajeOut
    nivel_riesgo: str
    tipo_riesgo: str
    acciones: Acciones
    mensajes_restantes_hoy: int


class AvisoIn(BaseModel):
    acepta: bool


class AvisoOut(BaseModel):
    alerta_id: int | None
    mensaje: str


# ---------- Utilidades ----------

def _conversacion_propia(db: Session, usuario: Usuario, conv_id: int) -> Conversacion:
    c = db.get(Conversacion, conv_id)
    if c is None or c.usuario_id != usuario.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Conversación no encontrada")
    return c


def _mensaje_out(m: MensajeIA) -> MensajeOut:
    return MensajeOut(id=m.id, emisor=m.emisor, texto=descifrar(m.contenido), creado_en=m.creado_en)


def _linea_crisis() -> LineaCrisis:
    s = get_settings()
    return LineaCrisis(nombre=s.linea_crisis_nombre, telefono=s.linea_crisis_telefono)


def _uso_hoy(db: Session, usuario_id: int) -> UsoDiario:
    hoy = date.today()
    uso = db.get(UsoDiario, (usuario_id, hoy))
    if uso is None:
        uso = UsoDiario(usuario_id=usuario_id, fecha=hoy, mensajes_enviados=0, minutos_juego=0)
        db.add(uso)
        db.flush()
    return uso


def _historial(db: Session, conv_id: int) -> list[dict]:
    """Últimos mensajes en el formato de la API de Claude (alternando usuario/asistente)."""
    filas = db.scalars(
        select(MensajeIA).where(MensajeIA.conversacion_id == conv_id)
        .order_by(MensajeIA.creado_en.desc(), MensajeIA.id.desc()).limit(HISTORIAL_MAX)
    ).all()[::-1]
    mensajes: list[dict] = []
    for m in filas:
        rol = "user" if m.emisor == "usuario" else "assistant"
        texto = descifrar(m.contenido)
        if mensajes and mensajes[-1]["role"] == rol:
            mensajes[-1]["content"] += "\n" + texto
        else:
            mensajes.append({"role": rol, "content": texto})
    while mensajes and mensajes[0]["role"] != "user":
        mensajes.pop(0)
    return mensajes


def _crear_alerta(db: Session, usuario_id: int, nivel: str, tipo: str, mensaje_id: int,
                  consentimiento: bool | None, destinos: list[tuple[str, str]]) -> Alerta:
    alerta = Alerta(usuario_id=usuario_id, origen="bot", nivel=nivel,
                    tipo_riesgo=tipo if tipo != "ninguno" else "no_especificado",
                    mensaje_id=mensaje_id, consentimiento_usuario=consentimiento, creado_en=ahora_utc())
    db.add(alerta)
    db.flush()
    for destino, medio in destinos:
        db.add(AlertaDestino(alerta_id=alerta.id, destino=destino, medio=medio))
    return alerta


def contexto_cuestionario(db: Session, usuario_id: int) -> str | None:
    """RF05: resumen ORIENTATIVO del último cuestionario inicial para que Rayito lo tome en cuenta."""
    partes = []
    for codigo, tema in (("PHQ9_ASQ", "ánimo bajo"), ("GAD7", "ansiedad")):
        ap = db.scalars(
            select(AplicacionCuestionario).join(Cuestionario, Cuestionario.id == AplicacionCuestionario.cuestionario_id)
            .where(AplicacionCuestionario.usuario_id == usuario_id, Cuestionario.codigo == codigo,
                   AplicacionCuestionario.terminado_en.is_not(None))
            .order_by(AplicacionCuestionario.terminado_en.desc(), AplicacionCuestionario.id.desc())
        ).first()
        if ap is None:
            continue
        sev = severidad(codigo, ap.puntaje_total)
        if sev:
            partes.append(f"síntomas de {tema} {sev}")
        if ap.resultado_tamizaje in ("positivo_no_agudo", "positivo_agudo"):
            partes.append("su tamizaje de riesgo salió positivo: mantente especialmente atento")
    if not partes:
        return None
    return ("En su cuestionario inicial (orientativo, NO es un diagnóstico y no debes mencionarlo como tal): "
            + "; ".join(partes) + ".")


# ---------- Rutas ----------

@router.post("/conversaciones", response_model=ConversacionOut, status_code=status.HTTP_201_CREATED)
def nueva_conversacion(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> ConversacionOut:
    c = Conversacion(usuario_id=usuario.id, iniciada_en=ahora_utc())
    db.add(c)
    db.commit()
    db.refresh(c)
    return ConversacionOut(id=c.id, iniciada_en=c.iniciada_en)


@router.get("/conversaciones", response_model=list[ConversacionOut])
def listar_conversaciones(usuario: Usuario = Depends(usuario_actual),
                          db: Session = Depends(get_db)) -> list[ConversacionOut]:
    filas = db.scalars(
        select(Conversacion).where(Conversacion.usuario_id == usuario.id)
        .order_by(Conversacion.iniciada_en.desc(), Conversacion.id.desc())
    ).all()
    return [ConversacionOut(id=c.id, iniciada_en=c.iniciada_en) for c in filas]


@router.get("/conversaciones/{conv_id}/mensajes", response_model=list[MensajeOut])
def ver_mensajes(conv_id: int, usuario: Usuario = Depends(usuario_actual),
                 db: Session = Depends(get_db)) -> list[MensajeOut]:
    _conversacion_propia(db, usuario, conv_id)
    filas = db.scalars(
        select(MensajeIA).where(MensajeIA.conversacion_id == conv_id).order_by(MensajeIA.creado_en, MensajeIA.id)
    ).all()
    return [_mensaje_out(m) for m in filas]


@router.post("/conversaciones/{conv_id}/mensajes", response_model=RespuestaChat)
def enviar_mensaje(conv_id: int, datos: MensajeIn, usuario: Usuario = Depends(usuario_actual),
                   db: Session = Depends(get_db), ia: ClienteIA | None = Depends(get_cliente_ia)) -> RespuestaChat:
    s = get_settings()
    _conversacion_propia(db, usuario, conv_id)
    texto = datos.texto.strip()
    if not texto:
        raise HTTPException(422, "El mensaje está vacío")

    if ia is None:
        raise HTTPException(
            status.HTTP_503_SERVICE_UNAVAILABLE,
            "Rayito no está disponible en este momento. Si estás en peligro, usa el botón de emergencia.",
        )

    # 1. Clasificar el riesgo ANTES de revisar el límite: si hay riesgo, Rayito responde siempre (RF43)
    historial = _historial(db, conv_id) + [{"role": "user", "content": texto}]
    if len(historial) >= 2 and historial[-2]["role"] == "user":  # dos mensajes seguidos del usuario
        historial[-2]["content"] += "\n" + texto
        historial.pop()
    try:
        clasif = ia.clasificar(historial)
    except Exception:
        clasif = None
    # Si no se pudo clasificar, por seguridad se trata como moderado (se muestran los recursos de ayuda)
    nivel = clasif.nivel if clasif else "moderado"
    tipo = clasif.tipo if clasif else "ninguno"

    # 2. Límite diario de mensajes gratis
    uso = _uso_hoy(db, usuario.id)
    if nivel == "sin_riesgo" and uso.mensajes_enviados >= s.mensajes_gratis_por_dia:
        db.rollback()
        raise HTTPException(
            status.HTTP_429_TOO_MANY_REQUESTS,
            f"Llegaste al límite de {s.mensajes_gratis_por_dia} mensajes de hoy. "
            "Los ejercicios de relajación y el botón de emergencia siguen disponibles.",
        )
    uso.mensajes_enviados += 1

    # 3. Guardar el mensaje del usuario (cifrado)
    msg_usuario = MensajeIA(conversacion_id=conv_id, emisor="usuario", contenido=cifrar(texto),
                            nivel_riesgo=nivel, tipo_riesgo=tipo,
                            modelo=clasif.modelo if clasif else None, creado_en=ahora_utc())
    db.add(msg_usuario)
    db.flush()

    # 4. Acciones según el riesgo (RF09)
    acciones = Acciones()
    if nivel in ("moderado", "muy_alto"):
        acciones.mostrar_linea_crisis = True
        acciones.linea_crisis = _linea_crisis()
        acciones.sugerir_cita = True
    if nivel == "moderado":
        acciones.preguntar_aviso_psicologo = True  # la app pregunta; respuesta en /chat/mensajes/{id}/aviso
    if nivel == "muy_alto":
        acciones.mostrar_boton_emergencia = True
        # Sin psicólogo asignado (etapa 1), la alerta va a la línea de crisis / autoridades (RF34).
        # El ENVÍO real queda pendiente del convenio con la línea de crisis: la alerta queda en estado "creada".
        alerta = _crear_alerta(db, usuario.id, nivel, tipo, msg_usuario.id, None,
                               [("linea_crisis", "llamada"), ("autoridades", "notificacion")])
        acciones.alerta_id = alerta.id

    # 5. Respuesta de Rayito
    es_menor = calcular_edad(usuario.fecha_nacimiento) < s.edad_mayoria
    linea = f"{s.linea_crisis_nombre} {s.linea_crisis_telefono or ''}".strip() if s.linea_crisis_telefono else None
    system = prompt_rayito(usuario.nombre.split()[0], es_menor, nivel, linea, contexto_cuestionario(db, usuario.id))
    try:
        respuesta_texto = ia.responder(system, historial)
    except Exception:
        respuesta_texto = ""
    if not respuesta_texto:
        respuesta_texto = (
            "Estoy aquí contigo. Ahora mismo tengo problemas para responder bien. "
            "Si estás en peligro, usa el botón de emergencia o llama a la línea de crisis."
        )

    msg_rayito = MensajeIA(conversacion_id=conv_id, emisor="rayito", contenido=cifrar(respuesta_texto),
                           modelo=ia.modelo_chat, creado_en=ahora_utc())
    db.add(msg_rayito)
    db.commit()

    return RespuestaChat(
        mensaje_usuario=_mensaje_out(msg_usuario),
        respuesta=_mensaje_out(msg_rayito),
        nivel_riesgo=nivel,
        tipo_riesgo=tipo,
        acciones=acciones,
        mensajes_restantes_hoy=max(0, s.mensajes_gratis_por_dia - uso.mensajes_enviados),
    )


@router.post("/mensajes/{mensaje_id}/aviso", response_model=AvisoOut)
def responder_aviso(mensaje_id: int, datos: AvisoIn, usuario: Usuario = Depends(usuario_actual),
                    db: Session = Depends(get_db)) -> AvisoOut:
    """Riesgo moderado: el usuario decide si se avisa a un psicólogo (RF09)."""
    m = db.get(MensajeIA, mensaje_id)
    if m is None or m.emisor != "usuario":
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Mensaje no encontrado")
    _conversacion_propia(db, usuario, m.conversacion_id)
    if m.nivel_riesgo != "moderado":
        raise HTTPException(status.HTTP_409_CONFLICT, "Este mensaje no requiere aviso")
    ya = db.scalars(select(Alerta).where(Alerta.mensaje_id == m.id)).first()
    if ya is not None:
        return AvisoOut(alerta_id=ya.id, mensaje="Ya se había registrado tu respuesta")
    if not datos.acepta:
        return AvisoOut(alerta_id=None, mensaje="Está bien, no avisaremos a nadie. Aquí seguimos para ti.")
    # Sin psicólogo asignado todavía (etapa 2), se avisará al psicólogo más cercano cuando exista el directorio
    alerta = _crear_alerta(db, usuario.id, "moderado", m.tipo_riesgo or "ninguno", m.id, True,
                           [("psicologo", "notificacion")])
    db.commit()
    return AvisoOut(alerta_id=alerta.id, mensaje="Gracias por confiar. Avisaremos a un psicólogo para que te contacte.")


# ---------- Reportar una respuesta de Rayito (RF38) ----------

class ReporteIn(BaseModel):
    motivo: str = Field(pattern="^(" + "|".join(MOTIVOS_REPORTE) + ")$")
    comentario: str | None = Field(default=None, max_length=500)


class ReporteOut(BaseModel):
    id: int
    mensaje: str


@router.post("/mensajes/{mensaje_id}/reporte", response_model=ReporteOut, status_code=status.HTTP_201_CREATED)
def reportar(mensaje_id: int, datos: ReporteIn, usuario: Usuario = Depends(usuario_actual),
             db: Session = Depends(get_db)) -> ReporteOut:
    """Solo respuestas de Rayito de una conversación propia. El desarrollador revisa los reportes (RF38)."""
    m = db.get(MensajeIA, mensaje_id)
    if m is None or m.emisor != "rayito":
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Mensaje no encontrado")
    _conversacion_propia(db, usuario, m.conversacion_id)
    ya = db.scalars(select(ReporteRespuesta).where(ReporteRespuesta.mensaje_id == m.id)).first()
    if ya is not None:
        return ReporteOut(id=ya.id, mensaje="Ya habías reportado esta respuesta. Gracias.")
    comentario = datos.comentario.strip() if datos.comentario else None
    r = ReporteRespuesta(mensaje_id=m.id, motivo=datos.motivo, comentario=cifrar(comentario) if comentario else None,
                         creado_en=ahora_utc())
    db.add(r)
    db.commit()
    return ReporteOut(id=r.id, mensaje="Gracias. Revisaremos esta respuesta para que Rayito mejore.")
