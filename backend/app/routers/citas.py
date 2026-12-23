"""Citas con psicólogos y relación psicólogo-paciente (RF06, RF12, RF13, RF27, RF28, RF30, RF44, RF49).

El pago de las citas se conecta cuando se elija la pasarela (RF33, RF53): por ahora pago_estado = "sin_pago".
"""

from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..agenda import a_local
from ..cifrado import cifrar, descifrar
from ..config import get_settings
from ..db import get_db
from ..models import (
    RAZONES_RECHAZO,
    Alerta,
    AlertaDestino,
    BitacoraAcceso,
    Calificacion,
    Cita,
    NotaSesion,
    Psicologo,
    RegistroAnimo,
    RelacionPaciente,
    Usuario,
)
from ..notificar import notificar
from ..security import ahora_utc
from .auth import usuario_actual
from .psicologos import calcular_libres, psicologo_aprobado, zona

router = APIRouter(tags=["Citas"])

MAX_CITAS_FUTURAS = 3  # por usuario, para evitar apartar muchos horarios


def _relacion(db: Session, usuario_id: int, psicologo_id: int) -> RelacionPaciente | None:
    return db.scalars(select(RelacionPaciente).where(RelacionPaciente.usuario_id == usuario_id,
                                                     RelacionPaciente.psicologo_id == psicologo_id)).first()


def _utc(f: datetime) -> datetime:
    """Fecha recibida (con o sin zona; sin zona = UTC) → UTC sin zona, sin segundos."""
    if f.tzinfo is not None:
        f = f.astimezone(timezone.utc).replace(tzinfo=None)
    return f.replace(second=0, microsecond=0)


def _horario_libre(db: Session, p: Psicologo, inicio: datetime, ignorar: Cita | None = None) -> bool:
    """El horario sigue libre. Al reprogramar, la cita actual no cuenta como ocupada."""
    dia_local = a_local(inicio, zona()).date()
    return inicio in calcular_libres(db, p, dia_local, 1, excluir_cita_id=ignorar.id if ignorar else None)


# ---------- Salida ----------

class CitaOut(BaseModel):
    id: int
    psicologo_id: int
    psicologo_nombre: str
    paciente_nombre: str
    inicio: datetime
    fin: datetime
    inicio_local: datetime
    modalidad: str
    direccion_consultorio: str | None
    estado: str
    cancelada_por: str | None
    precio_mxn: float
    pago_estado: str
    relacion_estado: str | None
    motivo_rechazo: str | None
    calificada: bool
    tiene_nota: bool


def _cita_out(db: Session, c: Cita) -> CitaOut:
    p = db.get(Psicologo, c.psicologo_id)
    up = db.get(Usuario, p.usuario_id)
    paciente = db.get(Usuario, c.usuario_id)
    rel = _relacion(db, c.usuario_id, c.psicologo_id)
    return CitaOut(
        id=c.id, psicologo_id=p.id, psicologo_nombre=up.nombre, paciente_nombre=paciente.nombre,
        inicio=c.inicio, fin=c.fin, inicio_local=a_local(c.inicio, zona()), modalidad=c.modalidad,
        direccion_consultorio=p.direccion_consultorio if c.modalidad == "presencial" else None,
        estado=c.estado, cancelada_por=c.cancelada_por, precio_mxn=float(c.precio_mxn), pago_estado=c.pago_estado,
        relacion_estado=rel.estado if rel else None,
        motivo_rechazo=rel.razon_rechazo if rel and rel.estado == "rechazada" else None,
        calificada=db.scalars(select(Calificacion).where(Calificacion.cita_id == c.id)).first() is not None,
        tiene_nota=db.scalars(select(NotaSesion).where(NotaSesion.cita_id == c.id)).first() is not None,
    )


def _mi_psicologo(db: Session, usuario: Usuario) -> Psicologo | None:
    return db.scalars(select(Psicologo).where(Psicologo.usuario_id == usuario.id)).first()


def _cita_propia(db: Session, usuario: Usuario, cita_id: int) -> tuple[Cita, str]:
    """Devuelve la cita y el papel del usuario en ella: 'paciente' o 'psicologo'."""
    c = db.get(Cita, cita_id)
    if c is not None:
        if c.usuario_id == usuario.id:
            return c, "paciente"
        p = _mi_psicologo(db, usuario)
        if p is not None and c.psicologo_id == p.id:
            return c, "psicologo"
    raise HTTPException(status.HTTP_404_NOT_FOUND, "Cita no encontrada")


# ---------- Agendar ----------

class AgendarIn(BaseModel):
    psicologo_id: int
    inicio: datetime = Field(description="UTC, tal como lo dio /psicologos/{id}/horarios")
    modalidad: str = Field(pattern="^(presencial|videollamada)$")


@router.post("/citas", response_model=CitaOut, status_code=status.HTTP_201_CREATED)
def agendar(datos: AgendarIn, usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> CitaOut:
    p = db.get(Psicologo, datos.psicologo_id)
    if p is None or p.estado != "aprobado":
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Psicólogo no encontrado")
    if p.usuario_id == usuario.id:
        raise HTTPException(status.HTTP_409_CONFLICT, "No puedes agendar contigo")
    if p.modalidad not in (datos.modalidad, "ambas"):
        raise HTTPException(status.HTTP_409_CONFLICT, "Este psicólogo no da citas de esa modalidad")
    rel = _relacion(db, usuario.id, p.id)
    if rel is not None and rel.estado == "rechazada":
        raise HTTPException(status.HTTP_409_CONFLICT,
                            "Este psicólogo no puede atenderte. Te sugerimos buscar otro en el directorio.")
    ahora = ahora_utc()
    futuras = db.scalars(select(Cita).where(Cita.usuario_id == usuario.id, Cita.estado == "agendada",
                                            Cita.inicio > ahora)).all()
    if len(futuras) >= MAX_CITAS_FUTURAS:
        raise HTTPException(status.HTTP_409_CONFLICT, f"Puedes tener hasta {MAX_CITAS_FUTURAS} citas próximas")
    inicio = _utc(datos.inicio)
    if not _horario_libre(db, p, inicio):
        raise HTTPException(status.HTTP_409_CONFLICT, "Ese horario ya no está disponible. Elige otro.")
    if rel is None:
        rel = RelacionPaciente(usuario_id=usuario.id, psicologo_id=p.id, estado="pendiente", creado_en=ahora)
        db.add(rel)
    c = Cita(usuario_id=usuario.id, psicologo_id=p.id, inicio=inicio,
             fin=inicio + timedelta(minutes=p.duracion_cita_min), modalidad=datos.modalidad, estado="agendada",
             precio_mxn=p.precio_mxn, pago_estado="sin_pago", creado_en=ahora)
    db.add(c)
    cuando = a_local(inicio, zona())
    notificar(db, p.usuario_id, "cita", "Nueva cita",
              f"{usuario.nombre} agendó una cita el {cuando:%d/%m} a las {cuando:%H:%M}."
              + (" Es un paciente nuevo: revisa si puedes atenderlo." if rel.estado == "pendiente" else ""))
    db.commit()
    return _cita_out(db, c)


@router.get("/citas", response_model=list[CitaOut])
def mis_citas(como: str = Query(default="paciente", pattern="^(paciente|psicologo)$"),
              usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[CitaOut]:
    if como == "paciente":
        q = select(Cita).where(Cita.usuario_id == usuario.id)
    else:
        p = _mi_psicologo(db, usuario)
        if p is None:
            return []
        q = select(Cita).where(Cita.psicologo_id == p.id)
    return [_cita_out(db, c) for c in db.scalars(q.order_by(Cita.inicio.desc()).limit(200)).all()]


# ---------- Cancelar, reprogramar y cerrar la cita ----------

class CancelarOut(BaseModel):
    cita: CitaOut
    mensaje: str


@router.post("/citas/{cita_id}/cancelar", response_model=CancelarOut)
def cancelar(cita_id: int, usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> CancelarOut:
    c, papel = _cita_propia(db, usuario, cita_id)
    ahora = ahora_utc()
    if c.estado != "agendada" or c.inicio <= ahora:
        raise HTTPException(status.HTTP_409_CONFLICT, "Esta cita ya no se puede cancelar")
    c.estado, c.cancelada_en = "cancelada", ahora
    c.cancelada_por = "usuario" if papel == "paciente" else "psicologo"  # valores del ENUM de MySQL
    limite = timedelta(hours=get_settings().horas_cancelacion_con_reembolso)
    if papel == "psicologo":
        mensaje = "Cita cancelada. Le avisaremos a tu paciente."  # RF30: cuenta para la comisión por cancelar
    elif c.inicio - ahora >= limite:
        mensaje = "Cita cancelada. Si ya la habías pagado, te devolvemos el total."  # RF44
    else:
        mensaje = "Cita cancelada. Faltaba menos de 1 hora, así que no hay reembolso."
    cuando = a_local(c.inicio, zona())
    otro = db.get(Psicologo, c.psicologo_id).usuario_id if papel == "paciente" else c.usuario_id
    notificar(db, otro, "cita", "Cita cancelada",
              f"{usuario.nombre} canceló la cita del {cuando:%d/%m} a las {cuando:%H:%M}.")
    if c.pago_estado == "pagado" and (papel == "psicologo" or c.inicio - ahora >= limite):
        c.pago_estado = "reembolsado"  # el reembolso real lo hará la pasarela de pagos
    db.commit()
    return CancelarOut(cita=_cita_out(db, c), mensaje=mensaje)


class ReprogramarIn(BaseModel):
    inicio: datetime


@router.post("/citas/{cita_id}/reprogramar", response_model=CitaOut)
def reprogramar(cita_id: int, datos: ReprogramarIn, usuario: Usuario = Depends(usuario_actual),
                db: Session = Depends(get_db)) -> CitaOut:
    c, papel = _cita_propia(db, usuario, cita_id)
    if papel != "paciente":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Solo el paciente reprograma; tú puedes cancelar")
    ahora = ahora_utc()
    if c.estado != "agendada" or c.inicio - ahora < timedelta(hours=get_settings().horas_cancelacion_con_reembolso):
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya no se puede reprogramar (falta menos de 1 hora)")
    nuevo = _utc(datos.inicio)
    p = db.get(Psicologo, c.psicologo_id)
    if not _horario_libre(db, p, nuevo, ignorar=c):
        raise HTTPException(status.HTTP_409_CONFLICT, "Ese horario ya no está disponible. Elige otro.")
    c.inicio, c.fin = nuevo, nuevo + (c.fin - c.inicio)
    db.commit()
    return _cita_out(db, c)


class CerrarIn(BaseModel):
    resultado: str = Field(pattern="^(completada|no_se_presento)$")


@router.post("/citas/{cita_id}/cerrar", response_model=CitaOut)
def cerrar(cita_id: int, datos: CerrarIn, usuario: Usuario = Depends(usuario_actual),
           db: Session = Depends(get_db)) -> CitaOut:
    """El psicólogo marca la cita como realizada o si el paciente no se presentó."""
    c, papel = _cita_propia(db, usuario, cita_id)
    if papel != "psicologo":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Solo el psicólogo cierra la cita")
    if c.estado != "agendada" or c.inicio > ahora_utc():
        raise HTTPException(status.HTTP_409_CONFLICT, "La cita todavía no empieza o ya estaba cerrada")
    c.estado = datos.resultado
    rel = _relacion(db, c.usuario_id, c.psicologo_id)
    if rel is not None and rel.estado == "pendiente" and datos.resultado == "completada":
        rel.estado = "activa"  # atenderlo equivale a aceptarlo
    db.commit()
    return _cita_out(db, c)


# ---------- Calificación (RF27) y notas de sesión (RF28) ----------

class CalificarIn(BaseModel):
    estrellas: int = Field(ge=1, le=5)
    comentario: str | None = Field(default=None, max_length=500)


@router.post("/citas/{cita_id}/calificar", response_model=CitaOut)
def calificar(cita_id: int, datos: CalificarIn, usuario: Usuario = Depends(usuario_actual),
              db: Session = Depends(get_db)) -> CitaOut:
    c, papel = _cita_propia(db, usuario, cita_id)
    if papel != "paciente" or c.estado != "completada":
        raise HTTPException(status.HTTP_409_CONFLICT, "Solo puedes calificar citas que ya se realizaron")
    if db.scalars(select(Calificacion).where(Calificacion.cita_id == c.id)).first():
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya calificaste esta cita")
    db.add(Calificacion(cita_id=c.id, estrellas=datos.estrellas,
                        comentario=(datos.comentario or "").strip() or None, creado_en=ahora_utc()))
    db.commit()
    return _cita_out(db, c)


class NotaIn(BaseModel):
    texto: str = Field(min_length=1, max_length=8000)


class NotaOut(BaseModel):
    texto: str | None


@router.get("/citas/{cita_id}/nota", response_model=NotaOut)
def ver_nota(cita_id: int, usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> NotaOut:
    c, papel = _cita_propia(db, usuario, cita_id)
    if papel != "psicologo":
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Cita no encontrada")
    n = db.scalars(select(NotaSesion).where(NotaSesion.cita_id == c.id)).first()
    return NotaOut(texto=descifrar(n.texto) if n else None)


@router.put("/citas/{cita_id}/nota", response_model=NotaOut)
def guardar_nota(cita_id: int, datos: NotaIn, usuario: Usuario = Depends(usuario_actual),
                 db: Session = Depends(get_db)) -> NotaOut:
    c, papel = _cita_propia(db, usuario, cita_id)
    if papel != "psicologo":
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Cita no encontrada")
    n = db.scalars(select(NotaSesion).where(NotaSesion.cita_id == c.id)).first()
    if n is None:
        n = NotaSesion(cita_id=c.id, psicologo_id=c.psicologo_id, creado_en=ahora_utc())
        db.add(n)
    n.texto = cifrar(datos.texto.strip())
    db.commit()
    return NotaOut(texto=datos.texto.strip())


# ---------- Pacientes del psicólogo (RF49) ----------

class PacienteOut(BaseModel):
    relacion_id: int
    nombre: str
    estado: str
    permiso_animo: bool
    proxima_cita: datetime | None


@router.get("/psicologos/yo/pacientes", response_model=list[PacienteOut])
def mis_pacientes(p: Psicologo = Depends(psicologo_aprobado), db: Session = Depends(get_db)) -> list[PacienteOut]:
    ahora = ahora_utc()
    salida = []
    for rel in db.scalars(select(RelacionPaciente).where(RelacionPaciente.psicologo_id == p.id)
                          .order_by(RelacionPaciente.creado_en.desc())).all():
        u = db.get(Usuario, rel.usuario_id)
        prox = db.scalars(select(Cita).where(Cita.usuario_id == u.id, Cita.psicologo_id == p.id,
                                             Cita.estado == "agendada", Cita.inicio > ahora)
                          .order_by(Cita.inicio)).first()
        salida.append(PacienteOut(relacion_id=rel.id, nombre=u.nombre, estado=rel.estado,
                                  permiso_animo=rel.permiso_animo,
                                  proxima_cita=a_local(prox.inicio, zona()) if prox else None))
    return salida


def _relacion_de(db: Session, p: Psicologo, relacion_id: int) -> RelacionPaciente:
    rel = db.get(RelacionPaciente, relacion_id)
    if rel is None or rel.psicologo_id != p.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Paciente no encontrado")
    return rel


class RespuestaPacienteIn(BaseModel):
    aceptar: bool
    razon: str | None = Field(default=None, pattern="^(" + "|".join(RAZONES_RECHAZO) + ")$")
    explicacion: str | None = Field(default=None, max_length=255)


@router.post("/psicologos/yo/pacientes/{relacion_id}/respuesta", response_model=PacienteOut)
def responder_paciente(relacion_id: int, datos: RespuestaPacienteIn, p: Psicologo = Depends(psicologo_aprobado),
                       db: Session = Depends(get_db)) -> PacienteOut:
    """Aceptar o rechazar a un paciente nuevo. Al rechazarlo se cancelan sus citas próximas (RF49)."""
    rel = _relacion_de(db, p, relacion_id)
    if rel.estado != "pendiente":
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya respondiste a este paciente")
    if datos.aceptar:
        rel.estado = "activa"
    else:
        if datos.razon is None:
            raise HTTPException(422, "Elige la razón")
        if datos.razon == "otra" and not (datos.explicacion or "").strip():
            raise HTTPException(422, "Explica la razón")
        rel.estado, rel.razon_rechazo = "rechazada", datos.razon
        rel.explicacion = (datos.explicacion or "").strip() or None
        ahora = ahora_utc()
        for c in db.scalars(select(Cita).where(Cita.usuario_id == rel.usuario_id, Cita.psicologo_id == p.id,
                                               Cita.estado == "agendada", Cita.inicio > ahora)).all():
            c.estado, c.cancelada_por, c.cancelada_en = "cancelada", "psicologo", ahora
            if c.pago_estado == "pagado":
                c.pago_estado = "reembolsado"
    nombre_psi = db.get(Usuario, p.usuario_id).nombre
    notificar(db, rel.usuario_id, "psicologo", "Tu psicólogo",
              f"{nombre_psi} aceptó atenderte." if datos.aceptar else
              f"{nombre_psi} no puede atenderte por ahora. Busca otro psicólogo en la Agenda.")
    db.commit()
    u = db.get(Usuario, rel.usuario_id)
    return PacienteOut(relacion_id=rel.id, nombre=u.nombre, estado=rel.estado, permiso_animo=rel.permiso_animo,
                       proxima_cita=None)


# ---------- Permisos del paciente (RF06, RF10) ----------

class PermisosIn(BaseModel):
    animo: bool


@router.put("/psicologos/{psicologo_id}/permisos", response_model=PermisosIn)
def dar_permisos(psicologo_id: int, datos: PermisosIn, usuario: Usuario = Depends(usuario_actual),
                 db: Session = Depends(get_db)) -> PermisosIn:
    """El paciente decide si su psicólogo puede ver su historial de ánimo. Lo puede quitar cuando quiera."""
    rel = _relacion(db, usuario.id, psicologo_id)
    if rel is None or rel.estado not in ("pendiente", "activa"):
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No tienes relación con este psicólogo")
    rel.permiso_animo = datos.animo
    db.commit()
    return PermisosIn(animo=rel.permiso_animo)


class AnimoPacienteOut(BaseModel):
    valor: int
    fecha: datetime


@router.get("/psicologos/yo/pacientes/{relacion_id}/animo", response_model=list[AnimoPacienteOut])
def animo_paciente(relacion_id: int, p: Psicologo = Depends(psicologo_aprobado),
                   db: Session = Depends(get_db)) -> list[AnimoPacienteOut]:
    """Solo con permiso del paciente. Las notas del ánimo NO se comparten. Queda en la bitácora."""
    rel = _relacion_de(db, p, relacion_id)
    if rel.estado != "activa" or not rel.permiso_animo:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Tu paciente no ha dado permiso para ver su ánimo")
    desde = ahora_utc() - timedelta(days=90)
    filas = db.scalars(select(RegistroAnimo).where(RegistroAnimo.usuario_id == rel.usuario_id,
                                                   RegistroAnimo.creado_en >= desde)
                       .order_by(RegistroAnimo.creado_en.desc())).all()
    db.add(BitacoraAcceso(quien_usuario_id=p.usuario_id, accion="leer", recurso="registros_animo",
                          titular_usuario_id=rel.usuario_id, motivo="psicólogo con permiso", creado_en=ahora_utc()))
    db.commit()
    return [AnimoPacienteOut(valor=f.valor, fecha=f.creado_en) for f in filas]


# ---------- Alertas de pacientes (panel del psicólogo, RF34) ----------

class AlertaPacienteOut(BaseModel):
    id: int
    paciente: str
    nivel: str
    origen: str
    fecha: datetime


@router.get("/psicologos/yo/alertas", response_model=list[AlertaPacienteOut])
def alertas_pacientes(p: Psicologo = Depends(psicologo_aprobado),
                      db: Session = Depends(get_db)) -> list[AlertaPacienteOut]:
    """Alertas de pacientes activos que pidieron avisar a un psicólogo o de riesgo muy alto (últimos 30 días)."""
    activos = {r.usuario_id for r in db.scalars(select(RelacionPaciente).where(
        RelacionPaciente.psicologo_id == p.id, RelacionPaciente.estado == "activa")).all()}
    if not activos:
        return []
    desde = ahora_utc() - timedelta(days=30)
    filas = db.scalars(select(Alerta).where(Alerta.usuario_id.in_(activos), Alerta.creado_en >= desde)
                       .order_by(Alerta.creado_en.desc())).all()
    salida = []
    for a in filas:
        destinos = {d.destino for d in db.scalars(select(AlertaDestino).where(AlertaDestino.alerta_id == a.id)).all()}
        if a.nivel == "muy_alto" or "psicologo" in destinos:
            salida.append(AlertaPacienteOut(id=a.id, paciente=db.get(Usuario, a.usuario_id).nombre, nivel=a.nivel,
                                            origen=a.origen, fecha=a.creado_en))
    return salida
