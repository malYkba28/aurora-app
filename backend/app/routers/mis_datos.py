"""Mis datos: el usuario descarga todo lo que Aurora guarda sobre él (derecho de acceso, RNF02).

PENDIENTE: revisar con asesoría legal qué ley de datos personales aplica hoy y si hay que incluir algo más.
No incluye las notas de sesión del psicólogo (son su registro profesional) ni datos de seguridad
(contraseñas, tokens). Las alertas de emergencia ya anónimas no se pueden ligar al usuario.
"""

from datetime import date, datetime
from decimal import Decimal

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..cifrado import descifrar
from ..db import get_db
from ..models import (Alerta, AplicacionCuestionario, Avatar, BitacoraAcceso, Calificacion, Cita, ContactoConfianza,
                      Conversacion, Gratitud, Inventario, LogroUsuario, MensajeIA, MensajePsicologo,
                      MovimientoSoles, Notificacion, Partida, Psicologo, RegistroAnimo, RelacionPaciente,
                      RespuestaCuestionario, Soporte, Tutor, UsoDiario, Usuario)
from ..security import ahora_utc
from .auth import usuario_actual

router = APIRouter(tags=["Cuenta"])

_OCULTAR = {"contrasena_hash", "token_hash", "refresh_hash"}


def _valor(v):
    if isinstance(v, bytes):
        try:
            return descifrar(v)
        except Exception:
            return None  # dato binario que no es texto (no se exporta)
    if isinstance(v, (datetime, date)):
        return v.isoformat()
    if isinstance(v, Decimal):
        return float(v)
    return v


def _fila(obj) -> dict:
    return {c.key: _valor(getattr(obj, c.key)) for c in obj.__table__.columns if c.key not in _OCULTAR}


def _filas(db: Session, q) -> list[dict]:
    return [_fila(o) for o in db.scalars(q).all()]


def reunir(db: Session, u: Usuario) -> dict:
    uid = u.id
    convs = db.scalars(select(Conversacion).where(Conversacion.usuario_id == uid)).all()
    conversaciones = [
        {**_fila(c), "mensajes": _filas(db, select(MensajeIA).where(MensajeIA.conversacion_id == c.id)
                                       .order_by(MensajeIA.id))} for c in convs]
    apls = db.scalars(select(AplicacionCuestionario).where(AplicacionCuestionario.usuario_id == uid)).all()
    cuestionarios = [
        {**_fila(a), "respuestas": _filas(db, select(RespuestaCuestionario)
                                          .where(RespuestaCuestionario.aplicacion_id == a.id))} for a in apls]
    psi = db.scalars(select(Psicologo).where(Psicologo.usuario_id == uid)).first()
    rels = db.scalars(select(RelacionPaciente).where(RelacionPaciente.usuario_id == uid)).all()
    mensajes_psi = _filas(db, select(MensajePsicologo).where(MensajePsicologo.relacion_id.in_([r.id for r in rels]))
                          .order_by(MensajePsicologo.id)) if rels else []
    accesos = []
    for b in db.scalars(select(BitacoraAcceso).where(BitacoraAcceso.titular_usuario_id == uid)
                        .order_by(BitacoraAcceso.id)).all():
        quien = db.get(Usuario, b.quien_usuario_id) if b.quien_usuario_id else None
        accesos.append({"fecha": _valor(b.creado_en), "accion": b.accion, "recurso": b.recurso,
                        "quien": "tú" if b.quien_usuario_id == uid else (quien.rol if quien else "sistema"),
                        "motivo": b.motivo})
    return {
        "generado_en": ahora_utc().isoformat(),
        "nota": "Fechas en UTC. No incluye contraseñas ni las notas de sesión de tu psicólogo.",
        "cuenta": _fila(u),
        "tutor": [_fila(t) for t in db.scalars(select(Tutor).where(Tutor.usuario_id == uid)).all()],
        "avatar": _fila(a) if (a := db.get(Avatar, uid)) else None,
        "contactos_de_confianza": _filas(db, select(ContactoConfianza).where(ContactoConfianza.usuario_id == uid)),
        "animo": _filas(db, select(RegistroAnimo).where(RegistroAnimo.usuario_id == uid)
                        .order_by(RegistroAnimo.id)),
        "cuestionarios": cuestionarios,
        "conversaciones_con_rayito": conversaciones,
        "alertas": _filas(db, select(Alerta).where(Alerta.usuario_id == uid)),
        "psicologos": _filas(db, select(RelacionPaciente).where(RelacionPaciente.usuario_id == uid)),
        "citas": _filas(db, select(Cita).where(Cita.usuario_id == uid).order_by(Cita.id)),
        "calificaciones": _filas(db, select(Calificacion).join(Cita, Cita.id == Calificacion.cita_id)
                                 .where(Cita.usuario_id == uid)),
        "mensajes_con_psicologo": mensajes_psi,
        "perfil_de_psicologo": _fila(psi) if psi else None,
        "soles": _filas(db, select(MovimientoSoles).where(MovimientoSoles.usuario_id == uid)),
        "partidas": _filas(db, select(Partida).where(Partida.usuario_id == uid)),
        "logros": _filas(db, select(LogroUsuario).where(LogroUsuario.usuario_id == uid)),
        "accesorios": _filas(db, select(Inventario).where(Inventario.usuario_id == uid)),
        "gratitud": _filas(db, select(Gratitud).where(Gratitud.usuario_id == uid)),
        "uso_diario": _filas(db, select(UsoDiario).where(UsoDiario.usuario_id == uid)),
        "avisos": _filas(db, select(Notificacion).where(Notificacion.usuario_id == uid)),
        "soporte": _filas(db, select(Soporte).where(Soporte.usuario_id == uid)),
        "quien_vio_tus_datos": accesos,
    }


@router.get("/cuenta/mis-datos")
def mis_datos(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> dict:
    datos = reunir(db, usuario)
    db.add(BitacoraAcceso(quien_usuario_id=usuario.id, accion="exportar", recurso="usuarios", recurso_id=usuario.id,
                          titular_usuario_id=usuario.id, motivo="El usuario descargó sus datos",
                          creado_en=ahora_utc()))
    db.commit()
    return datos
