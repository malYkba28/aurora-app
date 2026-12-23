"""Administración (RF40): aprobar psicólogos. Solo para el rol admin (el desarrollador)."""

from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..db import get_db
from ..cifrado import descifrar
from ..models import (BitacoraAcceso, MensajeIA, MensajePsicologo, Psicologo, RelacionPaciente, ReporteRespuesta,
                      Usuario)
from ..notificar import notificar
from ..security import ahora_utc
from .auth import usuario_actual
from .psicologos import PerfilOut, perfil_out

router = APIRouter(prefix="/admin", tags=["Administración"])


def admin_actual(usuario: Usuario = Depends(usuario_actual)) -> Usuario:
    if usuario.rol != "admin":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Solo para el administrador")
    return usuario


class SolicitudOut(PerfilOut):
    correo: str | None
    telefono: str | None


@router.get("/psicologos", response_model=list[SolicitudOut])
def solicitudes(estado: str = "pendiente", admin: Usuario = Depends(admin_actual),
                db: Session = Depends(get_db)) -> list[SolicitudOut]:
    filas = db.execute(select(Psicologo, Usuario).join(Usuario, Usuario.id == Psicologo.usuario_id)
                       .where(Psicologo.estado == estado).order_by(Psicologo.creado_en)).all()
    return [SolicitudOut(**perfil_out(p, u).model_dump(), correo=u.correo, telefono=u.telefono) for p, u in filas]


class DecisionIn(BaseModel):
    aprobar: bool
    motivo: str | None = Field(default=None, max_length=255)


@router.post("/psicologos/{psicologo_id}/decision", response_model=SolicitudOut)
def decidir(psicologo_id: int, datos: DecisionIn, admin: Usuario = Depends(admin_actual),
            db: Session = Depends(get_db)) -> SolicitudOut:
    """Aprobar después de revisar la cédula en el Registro Nacional de Profesionistas (a mano por ahora)."""
    p = db.get(Psicologo, psicologo_id)
    if p is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Solicitud no encontrada")
    u = db.get(Usuario, p.usuario_id)
    if datos.aprobar:
        p.estado, p.motivo_rechazo = "aprobado", None
        if u.rol == "usuario":
            u.rol = "psicologo"
    else:
        if not (datos.motivo or "").strip():
            raise HTTPException(422, "Escribe el motivo del rechazo")
        p.estado, p.motivo_rechazo = "rechazado", datos.motivo.strip()
        if u.rol == "psicologo":
            u.rol = "usuario"
    notificar(db, u.id, "psicologo", "Tu perfil de psicólogo",
              "¡Tu perfil fue aprobado! Ya apareces en la Agenda." if datos.aprobar
              else f"Tu solicitud no fue aprobada: {p.motivo_rechazo}. Puedes corregir tus datos.")
    db.add(BitacoraAcceso(quien_usuario_id=admin.id, accion="modificar", recurso="psicologos", recurso_id=p.id,
                          titular_usuario_id=u.id, motivo="aprobado" if datos.aprobar else f"rechazado: {p.motivo_rechazo}",
                          creado_en=ahora_utc()))
    db.commit()
    return SolicitudOut(**perfil_out(p, u).model_dump(), correo=u.correo, telefono=u.telefono)


# ---------- Revisión: respuestas de Rayito reportadas (RF38) y mensajes marcados (RF29) ----------

class ReporteOut(BaseModel):
    id: int
    motivo: str
    comentario: str | None
    respuesta_rayito: str = Field(description="Solo la respuesta del bot, no lo que escribió el usuario")
    nivel_riesgo: str | None
    fecha: datetime


@router.get("/reportes-rayito", response_model=list[ReporteOut])
def reportes_rayito(admin: Usuario = Depends(admin_actual), db: Session = Depends(get_db)) -> list[ReporteOut]:
    filas = db.scalars(select(ReporteRespuesta).where(ReporteRespuesta.revisado.is_(False))
                       .order_by(ReporteRespuesta.id)).all()
    salida = []
    for r in filas:
        m = db.get(MensajeIA, r.mensaje_id)
        salida.append(ReporteOut(id=r.id, motivo=r.motivo, comentario=descifrar(r.comentario),
                                 respuesta_rayito=descifrar(m.contenido), nivel_riesgo=m.nivel_riesgo, fecha=r.creado_en))
    if salida:
        db.add(BitacoraAcceso(quien_usuario_id=admin.id, accion="leer", recurso="reportes_respuestas",
                              motivo="revisión de respuestas reportadas (RF38)", creado_en=ahora_utc()))
        db.commit()
    return salida


@router.post("/reportes-rayito/{reporte_id}/revisado", status_code=status.HTTP_204_NO_CONTENT)
def reporte_revisado(reporte_id: int, admin: Usuario = Depends(admin_actual), db: Session = Depends(get_db)) -> Response:
    r = db.get(ReporteRespuesta, reporte_id)
    if r is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Reporte no encontrado")
    r.revisado = True
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


class MarcadoOut(BaseModel):
    id: int
    emisor: str
    motivo: str | None
    texto: str
    fecha: datetime


@router.get("/mensajes-marcados", response_model=list[MarcadoOut])
def mensajes_marcados(admin: Usuario = Depends(admin_actual), db: Session = Depends(get_db)) -> list[MarcadoOut]:
    """Solo los mensajes que la revisión automática marcó; el resto del chat no lo ve nadie más (RF29)."""
    filas = db.scalars(select(MensajePsicologo).where(MensajePsicologo.marcado.is_(True),
                                                      MensajePsicologo.revisado.is_(False))
                       .order_by(MensajePsicologo.id)).all()
    if filas:
        db.add(BitacoraAcceso(quien_usuario_id=admin.id, accion="leer", recurso="mensajes_psicologo",
                              motivo="mensajes marcados (RF29)", creado_en=ahora_utc()))
        db.commit()
    return [MarcadoOut(id=m.id, emisor=m.emisor, motivo=m.motivo, texto=descifrar(m.texto), fecha=m.creado_en)
            for m in filas]


@router.post("/mensajes-marcados/{mensaje_id}/revisado", status_code=status.HTTP_204_NO_CONTENT)
def marcado_revisado(mensaje_id: int, admin: Usuario = Depends(admin_actual), db: Session = Depends(get_db)) -> Response:
    m = db.get(MensajePsicologo, mensaje_id)
    if m is None or not m.marcado:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Mensaje no encontrado")
    m.revisado = True
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ---------- RF49: psicólogos que rechazan demasiados pacientes ----------

# Propuesta: en los últimos 90 días, 5 o más rechazos y al menos la mitad de los pacientes nuevos.
RECHAZOS_MINIMOS = 5
PROPORCION_MAXIMA = 0.5
DIAS_REVISION = 90


class RechazosOut(BaseModel):
    psicologo_id: int
    nombre: str
    correo: str | None
    pacientes_nuevos: int
    rechazados: int
    razones: dict[str, int]


@router.get("/rechazos", response_model=list[RechazosOut])
def rechazos(admin: Usuario = Depends(admin_actual), db: Session = Depends(get_db)) -> list[RechazosOut]:
    desde = ahora_utc() - timedelta(days=DIAS_REVISION)
    filas = db.execute(select(RelacionPaciente.psicologo_id, RelacionPaciente.estado, RelacionPaciente.razon_rechazo)
                       .where(RelacionPaciente.creado_en >= desde)).all()
    por_psi: dict[int, list] = {}
    for pid, estado, razon in filas:
        por_psi.setdefault(pid, []).append((estado, razon))
    salida = []
    for pid, rels in por_psi.items():
        rech = [r for e, r in rels if e == "rechazada"]
        if len(rech) < RECHAZOS_MINIMOS or len(rech) / len(rels) < PROPORCION_MAXIMA:
            continue
        p = db.get(Psicologo, pid)
        u = db.get(Usuario, p.usuario_id) if p else None
        razones: dict[str, int] = {}
        for r in rech:
            razones[r or "otra"] = razones.get(r or "otra", 0) + 1
        salida.append(RechazosOut(psicologo_id=pid, nombre=u.nombre if u else "?", correo=u.correo if u else None,
                                  pacientes_nuevos=len(rels), rechazados=len(rech), razones=razones))
    return sorted(salida, key=lambda x: -x.rechazados)
