"""Cuestionario inicial (RF04, RF05) y preguntas complementarias de seguridad.

- PHQ9_ASQ y GAD7: los textos OFICIALES se cargan con scripts/cargar_cuestionario.py.
  Mientras no estén cargados, GET /cuestionarios/inicial responde 503.
- COMPLEMENTARIAS: texto propio de Aurora (migración 03).
- Al usuario NO se le muestra el puntaje: se guarda y Rayito lo usa como contexto (decisión del equipo).
"""

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..config import get_settings
from ..db import get_db
from ..models import (
    Alerta,
    AlertaDestino,
    AplicacionCuestionario,
    Cuestionario,
    Pregunta,
    RespuestaCuestionario,
    Usuario,
)
from ..security import ahora_utc
from ..tamizaje import PreguntaInfo, calificar, faltantes, interpretar_complementarias, valor_valido
from .auth import usuario_actual

router = APIRouter(prefix="/cuestionarios", tags=["Cuestionario inicial"])

INICIALES = ("PHQ9_ASQ", "GAD7")
COMPLEMENTARIAS = "COMPLEMENTARIAS"


class PreguntaOut(BaseModel):
    id: int
    orden: int
    texto: str
    tipo_respuesta: str
    opciones: list[str] | None
    es_tamizaje_riesgo: bool = Field(description="True si una respuesta distinta de 0 cuenta como tamizaje positivo")
    solo_si_hay_riesgo: bool = Field(description="True en la pregunta de agudeza: se muestra solo si alguna de riesgo fue sí")


class CuestionarioOut(BaseModel):
    codigo: str
    nombre: str
    preguntas: list[PreguntaOut]


class RespuestaIn(BaseModel):
    pregunta_id: int
    valor: int


class RespuestasIn(BaseModel):
    respuestas: list[RespuestaIn]
    aplicacion_origen_id: int | None = Field(default=None, description="Solo en COMPLEMENTARIAS: el cuestionario que salió positivo")


class LineaCrisis(BaseModel):
    nombre: str
    telefono: str | None


class Acciones(BaseModel):
    mostrar_linea_crisis: bool = False
    linea_crisis: LineaCrisis | None = None
    sugerir_cita: bool = False
    preguntar_aviso_psicologo: bool = False
    mostrar_boton_emergencia: bool = False
    alerta_id: int | None = None


class ResultadoOut(BaseModel):
    aplicacion_id: int
    siguiente: str = Field(description="continuar | preguntas_complementarias | emergencia")
    acciones: Acciones


class AvisoIn(BaseModel):
    acepta: bool


class AvisoOut(BaseModel):
    alerta_id: int | None
    mensaje: str


# ---------- utilidades ----------

def _cuestionario(db: Session, codigo: str) -> Cuestionario:
    c = db.scalars(select(Cuestionario).where(Cuestionario.codigo == codigo, Cuestionario.activo.is_(True))
                   .order_by(Cuestionario.id.desc())).first()
    if c is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Cuestionario no encontrado")
    return c


def _preguntas(db: Session, c: Cuestionario) -> list[Pregunta]:
    return list(db.scalars(select(Pregunta).where(Pregunta.cuestionario_id == c.id).order_by(Pregunta.orden)).all())


def _info(p: Pregunta) -> PreguntaInfo:
    return PreguntaInfo(p.id, p.orden, p.tipo_respuesta, p.es_tamizaje_riesgo, p.es_agudeza)


def _out(c: Cuestionario, preguntas: list[Pregunta]) -> CuestionarioOut:
    return CuestionarioOut(codigo=c.codigo, nombre=c.nombre, preguntas=[
        PreguntaOut(id=p.id, orden=p.orden, texto=p.texto, tipo_respuesta=p.tipo_respuesta,
                    opciones=p.opciones if p.tipo_respuesta != "si_no" else (p.opciones or ["No", "Sí"]),
                    es_tamizaje_riesgo=p.es_tamizaje_riesgo and not p.es_agudeza,
                    solo_si_hay_riesgo=p.es_agudeza) for p in preguntas])


def _linea() -> LineaCrisis:
    s = get_settings()
    return LineaCrisis(nombre=s.linea_crisis_nombre, telefono=s.linea_crisis_telefono)


def _alerta(db: Session, usuario_id: int, nivel: str, tipo: str, aplicacion_id: int, consentimiento: bool | None,
            destinos: list[tuple[str, str]]) -> Alerta:
    a = Alerta(usuario_id=usuario_id, origen="cuestionario", nivel=nivel,
               tipo_riesgo=tipo if tipo != "ninguno" else "no_especificado", aplicacion_id=aplicacion_id,
               consentimiento_usuario=consentimiento, creado_en=ahora_utc())
    db.add(a)
    db.flush()
    for destino, medio in destinos:
        db.add(AlertaDestino(alerta_id=a.id, destino=destino, medio=medio))
    return a


def cuestionario_inicial_completo(db: Session, usuario_id: int) -> bool:
    """True si el usuario ya terminó PHQ9_ASQ y GAD7 al menos una vez."""
    hechos = set(db.scalars(
        select(Cuestionario.codigo).join(AplicacionCuestionario, AplicacionCuestionario.cuestionario_id == Cuestionario.id)
        .where(AplicacionCuestionario.usuario_id == usuario_id, AplicacionCuestionario.terminado_en.is_not(None))
    ).all())
    return all(c in hechos for c in INICIALES)


# ---------- rutas ----------

@router.get("/inicial", response_model=list[CuestionarioOut])
def inicial(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[CuestionarioOut]:
    salida = []
    for codigo in INICIALES:
        c = _cuestionario(db, codigo)
        preguntas = _preguntas(db, c)
        if not preguntas:
            raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE,
                                "El cuestionario todavía no está disponible (faltan los textos oficiales)")
        salida.append(_out(c, preguntas))
    return salida


@router.get("/complementarias", response_model=CuestionarioOut)
def complementarias(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> CuestionarioOut:
    c = _cuestionario(db, COMPLEMENTARIAS)
    return _out(c, _preguntas(db, c))


@router.post("/{codigo}/respuestas", response_model=ResultadoOut, status_code=status.HTTP_201_CREATED)
def responder(codigo: str, datos: RespuestasIn, usuario: Usuario = Depends(usuario_actual),
              db: Session = Depends(get_db)) -> ResultadoOut:
    if codigo not in INICIALES + (COMPLEMENTARIAS,):
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Cuestionario no encontrado")
    c = _cuestionario(db, codigo)
    preguntas = _preguntas(db, c)
    if not preguntas:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, "El cuestionario todavía no está disponible")
    por_id = {p.id: p for p in preguntas}

    respuestas: dict[int, int] = {}
    for r in datos.respuestas:
        p = por_id.get(r.pregunta_id)
        if p is None:
            raise HTTPException(422, f"La pregunta {r.pregunta_id} no es de este cuestionario")
        if r.pregunta_id in respuestas:
            raise HTTPException(422, f"La pregunta {p.orden} se contestó dos veces")
        if not valor_valido(p.tipo_respuesta, r.valor):
            raise HTTPException(422, f"Respuesta inválida en la pregunta {p.orden}")
        respuestas[r.pregunta_id] = r.valor

    infos = [_info(p) for p in preguntas]
    falta = faltantes(infos, respuestas)
    if falta:
        raise HTTPException(422, f"Faltan respuestas en las preguntas: {falta}")

    if codigo == COMPLEMENTARIAS and datos.aplicacion_origen_id is not None:
        origen = db.get(AplicacionCuestionario, datos.aplicacion_origen_id)
        if origen is None or origen.usuario_id != usuario.id:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Cuestionario de origen no encontrado")

    ahora = ahora_utc()
    acciones = Acciones()
    if codigo == COMPLEMENTARIAS:
        nivel, tipo = interpretar_complementarias({por_id[pid].orden: v for pid, v in respuestas.items()})
        resultado = {"sin_riesgo": "negativo", "moderado": "positivo_no_agudo", "muy_alto": "positivo_agudo"}[nivel]
        puntaje = None
    else:
        puntaje, resultado = calificar(infos, respuestas)
        nivel = {None: "sin_riesgo", "negativo": "sin_riesgo", "positivo_no_agudo": "moderado",
                 "positivo_agudo": "muy_alto"}[resultado]
        tipo = "intencion_suicida" if resultado == "positivo_agudo" else "ninguno"

    ap = AplicacionCuestionario(usuario_id=usuario.id, cuestionario_id=c.id, puntaje_total=puntaje,
                                resultado_tamizaje=resultado, iniciado_en=ahora, terminado_en=ahora)
    db.add(ap)
    db.flush()
    for pid, v in respuestas.items():
        db.add(RespuestaCuestionario(aplicacion_id=ap.id, pregunta_id=pid, valor=v))

    if nivel == "muy_alto":
        a = _alerta(db, usuario.id, "muy_alto", tipo, ap.id, None,
                    [("linea_crisis", "llamada"), ("autoridades", "notificacion")])
        acciones = Acciones(mostrar_linea_crisis=True, linea_crisis=_linea(), sugerir_cita=True,
                            mostrar_boton_emergencia=True, alerta_id=a.id)
        siguiente = "emergencia"
    elif nivel == "moderado" and codigo != COMPLEMENTARIAS:
        # Tamizaje positivo no agudo: primero las preguntas complementarias
        acciones = Acciones(mostrar_linea_crisis=True, linea_crisis=_linea(), sugerir_cita=True)
        siguiente = "preguntas_complementarias"
    elif nivel == "moderado":
        acciones = Acciones(mostrar_linea_crisis=True, linea_crisis=_linea(), sugerir_cita=True,
                            preguntar_aviso_psicologo=True)
        siguiente = "continuar"
    else:
        siguiente = "continuar"

    db.commit()
    return ResultadoOut(aplicacion_id=ap.id, siguiente=siguiente, acciones=acciones)


@router.post("/aplicaciones/{aplicacion_id}/aviso", response_model=AvisoOut)
def aviso(aplicacion_id: int, datos: AvisoIn, usuario: Usuario = Depends(usuario_actual),
          db: Session = Depends(get_db)) -> AvisoOut:
    """Riesgo moderado en las complementarias: el usuario decide si se avisa a un psicólogo."""
    ap = db.get(AplicacionCuestionario, aplicacion_id)
    if ap is None or ap.usuario_id != usuario.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No encontrado")
    c = db.get(Cuestionario, ap.cuestionario_id)
    if c.codigo != COMPLEMENTARIAS or ap.resultado_tamizaje != "positivo_no_agudo":
        raise HTTPException(status.HTTP_409_CONFLICT, "Este cuestionario no requiere aviso")
    ya = db.scalars(select(Alerta).where(Alerta.aplicacion_id == ap.id)).first()
    if ya is not None:
        return AvisoOut(alerta_id=ya.id, mensaje="Ya se había registrado tu respuesta")
    if not datos.acepta:
        return AvisoOut(alerta_id=None, mensaje="Está bien, no avisaremos a nadie. Aquí seguimos para ti.")
    respuestas = {db.get(Pregunta, r.pregunta_id).orden: r.valor for r in db.scalars(
        select(RespuestaCuestionario).where(RespuestaCuestionario.aplicacion_id == ap.id)).all()}
    _, tipo = interpretar_complementarias(respuestas)
    a = _alerta(db, usuario.id, "moderado", tipo, ap.id, True, [("psicologo", "notificacion")])
    db.commit()
    return AvisoOut(alerta_id=a.id, mensaje="Gracias por confiar. Avisaremos a un psicólogo para que te contacte.")
