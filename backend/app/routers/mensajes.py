"""Chat psicólogo-paciente (RF29), lectura de chats con Rayito con permiso (RF10) y notificaciones."""

from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..cifrado import cifrar, descifrar
from ..db import get_db
from ..moderacion import revisar
from ..models import (
    BitacoraAcceso,
    Conversacion,
    MensajeIA,
    MensajePsicologo,
    Notificacion,
    Psicologo,
    RelacionPaciente,
    Usuario,
)
from ..notificar import notificar
from ..security import ahora_utc
from .auth import usuario_actual

router = APIRouter(tags=["Chat con el psicólogo"])


def _mi_psicologo(db: Session, u: Usuario) -> Psicologo | None:
    return db.scalars(select(Psicologo).where(Psicologo.usuario_id == u.id)).first()


def _relacion_propia(db: Session, u: Usuario, relacion_id: int) -> tuple[RelacionPaciente, str]:
    """La relación y el papel del usuario en ella: 'paciente' o 'psicologo'."""
    rel = db.get(RelacionPaciente, relacion_id)
    if rel is not None:
        if rel.usuario_id == u.id:
            return rel, "paciente"
        p = _mi_psicologo(db, u)
        if p is not None and rel.psicologo_id == p.id:
            return rel, "psicologo"
    raise HTTPException(status.HTTP_404_NOT_FOUND, "Conversación no encontrada")


def _otro_usuario_id(db: Session, rel: RelacionPaciente, papel: str) -> int:
    return db.get(Psicologo, rel.psicologo_id).usuario_id if papel == "paciente" else rel.usuario_id


# ---------- Lista de chats ----------

class ChatOut(BaseModel):
    relacion_id: int
    papel: str = Field(description="Tu papel: paciente o psicologo")
    con: str = Field(description="Nombre de la otra persona")
    yo_acepte: bool
    otro_acepto: bool
    activo: bool
    ultimo: str | None
    ultimo_en: datetime | None
    sin_leer: int
    permiso_chats: bool


def _chat_out(db: Session, rel: RelacionPaciente, papel: str) -> ChatOut:
    otro = db.get(Usuario, _otro_usuario_id(db, rel, papel))
    ultimo = db.scalars(select(MensajePsicologo).where(MensajePsicologo.relacion_id == rel.id)
                        .order_by(MensajePsicologo.id.desc())).first()
    sin_leer = int(db.scalar(select(func.count(MensajePsicologo.id)).where(
        MensajePsicologo.relacion_id == rel.id, MensajePsicologo.emisor != papel,
        MensajePsicologo.leido_en.is_(None))) or 0)
    yo, el = (rel.chat_paciente, rel.chat_psicologo) if papel == "paciente" else (rel.chat_psicologo, rel.chat_paciente)
    return ChatOut(relacion_id=rel.id, papel=papel, con=otro.nombre, yo_acepte=yo, otro_acepto=el,
                   activo=yo and el and rel.estado == "activa",
                   ultimo=descifrar(ultimo.texto)[:80] if ultimo else None,
                   ultimo_en=ultimo.creado_en if ultimo else None, sin_leer=sin_leer,
                   permiso_chats=rel.permiso_chats)


@router.get("/chats-psicologo", response_model=list[ChatOut])
def mis_chats(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[ChatOut]:
    """Relaciones activas: las mías como paciente y, si soy psicólogo, las de mis pacientes."""
    salida = [_chat_out(db, r, "paciente") for r in db.scalars(select(RelacionPaciente).where(
        RelacionPaciente.usuario_id == usuario.id, RelacionPaciente.estado == "activa")).all()]
    p = _mi_psicologo(db, usuario)
    if p is not None and p.estado == "aprobado":
        salida += [_chat_out(db, r, "psicologo") for r in db.scalars(select(RelacionPaciente).where(
            RelacionPaciente.psicologo_id == p.id, RelacionPaciente.estado == "activa")).all()]
    return sorted(salida, key=lambda c: c.ultimo_en or datetime.min, reverse=True)


class AceptarIn(BaseModel):
    acepto: bool


@router.put("/chats-psicologo/{relacion_id}/aceptar", response_model=ChatOut)
def aceptar_chat(relacion_id: int, datos: AceptarIn, usuario: Usuario = Depends(usuario_actual),
                 db: Session = Depends(get_db)) -> ChatOut:
    """El chat solo se abre si los dos aceptan (RF29). Cualquiera lo puede cerrar."""
    rel, papel = _relacion_propia(db, usuario, relacion_id)
    if rel.estado != "activa":
        raise HTTPException(status.HTTP_409_CONFLICT, "El chat se abre cuando el psicólogo ya te atiende")
    if papel == "paciente":
        rel.chat_paciente = datos.acepto
    else:
        rel.chat_psicologo = datos.acepto
    if datos.acepto:
        notificar(db, _otro_usuario_id(db, rel, papel), "mensaje", "Chat",
                  f"{usuario.nombre} quiere abrir el chat contigo en Aurora.")
    db.commit()
    return _chat_out(db, rel, papel)


class MensajeOut(BaseModel):
    id: int
    mio: bool
    texto: str
    fecha: datetime


@router.get("/chats-psicologo/{relacion_id}/mensajes", response_model=list[MensajeOut])
def ver_mensajes(relacion_id: int, usuario: Usuario = Depends(usuario_actual),
                 db: Session = Depends(get_db)) -> list[MensajeOut]:
    rel, papel = _relacion_propia(db, usuario, relacion_id)
    filas = db.scalars(select(MensajePsicologo).where(MensajePsicologo.relacion_id == rel.id)
                       .order_by(MensajePsicologo.id.desc()).limit(200)).all()
    ahora = ahora_utc()
    for m in filas:
        if m.emisor != papel and m.leido_en is None:
            m.leido_en = ahora
    db.commit()
    return [MensajeOut(id=m.id, mio=m.emisor == papel, texto=descifrar(m.texto), fecha=m.creado_en)
            for m in reversed(filas)]


class MensajeIn(BaseModel):
    texto: str = Field(min_length=1, max_length=2000)


@router.post("/chats-psicologo/{relacion_id}/mensajes", response_model=MensajeOut,
             status_code=status.HTTP_201_CREATED)
def enviar(relacion_id: int, datos: MensajeIn, usuario: Usuario = Depends(usuario_actual),
           db: Session = Depends(get_db)) -> MensajeOut:
    rel, papel = _relacion_propia(db, usuario, relacion_id)
    if rel.estado != "activa" or not (rel.chat_paciente and rel.chat_psicologo):
        raise HTTPException(status.HTTP_409_CONFLICT, "El chat se abre cuando los dos lo aceptan")
    texto = datos.texto.strip()
    if not texto:
        raise HTTPException(422, "Escribe un mensaje")
    motivo = revisar(texto)
    m = MensajePsicologo(relacion_id=rel.id, emisor=papel, texto=cifrar(texto), marcado=motivo is not None,
                         motivo=motivo, creado_en=ahora_utc())
    db.add(m)
    notificar(db, _otro_usuario_id(db, rel, papel), "mensaje", "Mensaje nuevo",
              f"{usuario.nombre} te escribió en Aurora.")  # sin el texto: puede ser sensible
    db.commit()
    return MensajeOut(id=m.id, mio=True, texto=texto, fecha=m.creado_en)


# ---------- El psicólogo lee los chats con Rayito, solo con permiso (RF10) ----------

class PermisoChatsIn(BaseModel):
    chats: bool


@router.put("/chats-psicologo/{relacion_id}/permiso-rayito", response_model=ChatOut)
def permiso_rayito(relacion_id: int, datos: PermisoChatsIn, usuario: Usuario = Depends(usuario_actual),
                   db: Session = Depends(get_db)) -> ChatOut:
    rel, papel = _relacion_propia(db, usuario, relacion_id)
    if papel != "paciente":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Solo el paciente da este permiso")
    rel.permiso_chats = datos.chats
    db.commit()
    return _chat_out(db, rel, papel)


class MensajeRayitoOut(BaseModel):
    emisor: str
    texto: str
    fecha: datetime
    nivel_riesgo: str | None


@router.get("/chats-psicologo/{relacion_id}/rayito", response_model=list[MensajeRayitoOut])
def chats_con_rayito(relacion_id: int, usuario: Usuario = Depends(usuario_actual),
                     db: Session = Depends(get_db)) -> list[MensajeRayitoOut]:
    """Últimos 30 días. Cada lectura queda en la bitácora."""
    rel, papel = _relacion_propia(db, usuario, relacion_id)
    if papel != "psicologo" or rel.estado != "activa" or not rel.permiso_chats:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Tu paciente no ha dado permiso para ver sus chats con Rayito")
    desde = ahora_utc() - timedelta(days=30)
    filas = db.scalars(select(MensajeIA).join(Conversacion, Conversacion.id == MensajeIA.conversacion_id)
                       .where(Conversacion.usuario_id == rel.usuario_id, MensajeIA.creado_en >= desde)
                       .order_by(MensajeIA.id)).all()
    db.add(BitacoraAcceso(quien_usuario_id=usuario.id, accion="leer", recurso="mensajes_ia",
                          titular_usuario_id=rel.usuario_id, motivo="psicólogo con permiso", creado_en=ahora_utc()))
    db.commit()
    return [MensajeRayitoOut(emisor=m.emisor, texto=descifrar(m.contenido), fecha=m.creado_en,
                             nivel_riesgo=m.nivel_riesgo) for m in filas]


# ---------- Notificaciones dentro de la app ----------

class NotificacionOut(BaseModel):
    id: int
    tipo: str
    titulo: str
    cuerpo: str
    leida: bool
    fecha: datetime


class BandejaOut(BaseModel):
    sin_leer: int
    notificaciones: list[NotificacionOut]


@router.get("/notificaciones", response_model=BandejaOut)
def bandeja(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> BandejaOut:
    filas = db.scalars(select(Notificacion).where(Notificacion.usuario_id == usuario.id)
                       .order_by(Notificacion.id.desc()).limit(50)).all()
    sin_leer = int(db.scalar(select(func.count(Notificacion.id)).where(
        Notificacion.usuario_id == usuario.id, Notificacion.leida_en.is_(None))) or 0)
    return BandejaOut(sin_leer=sin_leer, notificaciones=[
        NotificacionOut(id=n.id, tipo=n.tipo, titulo=n.titulo, cuerpo=n.cuerpo, leida=n.leida_en is not None,
                        fecha=n.creado_en) for n in filas])


@router.post("/notificaciones/leer", response_model=BandejaOut)
def leer_todas(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> BandejaOut:
    ahora = ahora_utc()
    for n in db.scalars(select(Notificacion).where(Notificacion.usuario_id == usuario.id,
                                                   Notificacion.leida_en.is_(None))).all():
        n.leida_en = ahora
    db.commit()
    return bandeja(usuario, db)
