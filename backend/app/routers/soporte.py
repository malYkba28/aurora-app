"""Ayuda y soporte (RF47): preguntas frecuentes y mensajes al desarrollador."""

from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..cifrado import cifrar, descifrar
from ..db import get_db
from ..models import Soporte, Usuario
from ..notificar import notificar
from ..security import ahora_utc
from .admin import admin_actual
from .auth import usuario_actual

router = APIRouter(tags=["Soporte"])

TEMAS = ("cuenta", "citas", "pagos", "app", "seguridad", "otro")

# PENDIENTE: revisar los textos con el equipo (y con asesoría legal los de privacidad).
PREGUNTAS = [
    ("¿Aurora sustituye a un psicólogo?",
     "No. Aurora te acompaña y te ayuda a encontrar un psicólogo, pero no da diagnósticos ni sustituye la "
     "atención de un profesional. Si estás en peligro, usa el botón de Ayuda."),
    ("¿Quién puede leer mis conversaciones?",
     "Solo tú. Se guardan cifradas. Tu psicólogo solo las ve si tú le das permiso, y puedes quitarlo cuando quieras."),
    ("¿Qué pasa cuando presiono el botón de Ayuda?",
     "Te pedimos confirmar, llamamos a la línea de ayuda, registramos tu alerta con tu ubicación si el "
     "celular la tiene y te preguntamos si quieres avisar a tus contactos de confianza."),
    ("¿Cómo cancelo una cita?",
     "En Agenda → Mis citas. Si cancelas con más de 1 hora de anticipación, se te devuelve el pago completo."),
    ("¿Cómo gano Soles?",
     "Registrando tu ánimo, haciendo ejercicios de relajación, jugando y consiguiendo logros. "
     "Puedes jugar hasta 30 minutos al día; los ejercicios de respiración no cuentan."),
    ("¿Cómo borro mi cuenta?",
     "En Perfil → Borrar mi cuenta y mis datos. Se borra todo y no se puede deshacer."),
]


class PreguntaOut(BaseModel):
    pregunta: str
    respuesta: str


@router.get("/ayuda/preguntas", response_model=list[PreguntaOut])
def preguntas() -> list[PreguntaOut]:
    return [PreguntaOut(pregunta=p, respuesta=r) for p, r in PREGUNTAS]


class SoporteIn(BaseModel):
    tema: str = Field(pattern="^(" + "|".join(TEMAS) + ")$")
    mensaje: str = Field(min_length=5, max_length=2000)


class SoporteOut(BaseModel):
    id: int
    tema: str
    mensaje: str
    respuesta: str | None
    estado: str
    fecha: datetime
    respondido_en: datetime | None


def _out(s: Soporte) -> SoporteOut:
    return SoporteOut(id=s.id, tema=s.tema, mensaje=descifrar(s.mensaje), respuesta=descifrar(s.respuesta),
                      estado=s.estado, fecha=s.creado_en, respondido_en=s.respondido_en)


@router.post("/soporte", response_model=SoporteOut, status_code=status.HTTP_201_CREATED)
def escribir(datos: SoporteIn, usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> SoporteOut:
    abiertos = db.scalars(select(Soporte).where(Soporte.usuario_id == usuario.id, Soporte.estado == "abierto")).all()
    if len(abiertos) >= 5:
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya tienes 5 mensajes sin responder. Te contestaremos pronto.")
    s = Soporte(usuario_id=usuario.id, tema=datos.tema, mensaje=cifrar(datos.mensaje.strip()), estado="abierto",
                creado_en=ahora_utc())
    db.add(s)
    db.commit()
    return _out(s)


@router.get("/soporte", response_model=list[SoporteOut])
def mis_mensajes(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[SoporteOut]:
    return [_out(s) for s in db.scalars(select(Soporte).where(Soporte.usuario_id == usuario.id)
                                        .order_by(Soporte.id.desc()).limit(50)).all()]


class SoporteAdminOut(SoporteOut):
    usuario: str
    correo: str | None


@router.get("/admin/soporte", response_model=list[SoporteAdminOut])
def bandeja_soporte(estado: str = "abierto", admin: Usuario = Depends(admin_actual),
                    db: Session = Depends(get_db)) -> list[SoporteAdminOut]:
    filas = db.execute(select(Soporte, Usuario).join(Usuario, Usuario.id == Soporte.usuario_id)
                       .where(Soporte.estado == estado).order_by(Soporte.id)).all()
    return [SoporteAdminOut(**_out(s).model_dump(), usuario=u.nombre, correo=u.correo) for s, u in filas]


class RespuestaIn(BaseModel):
    respuesta: str = Field(min_length=2, max_length=2000)


@router.post("/admin/soporte/{soporte_id}/respuesta", response_model=SoporteOut)
def responder(soporte_id: int, datos: RespuestaIn, admin: Usuario = Depends(admin_actual),
              db: Session = Depends(get_db)) -> SoporteOut:
    s = db.get(Soporte, soporte_id)
    if s is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Mensaje no encontrado")
    s.respuesta, s.estado, s.respondido_en = cifrar(datos.respuesta.strip()), "respondido", ahora_utc()
    notificar(db, s.usuario_id, "sistema", "Soporte", "Te respondimos en Perfil → Ayuda y soporte.")
    db.commit()
    return _out(s)
