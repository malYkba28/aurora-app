"""Administración (RF40): aprobar psicólogos. Solo para el rol admin (el desarrollador)."""

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..db import get_db
from ..models import BitacoraAcceso, Psicologo, Usuario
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
    db.add(BitacoraAcceso(quien_usuario_id=admin.id, accion="modificar", recurso="psicologos", recurso_id=p.id,
                          titular_usuario_id=u.id, motivo="aprobado" if datos.aprobar else f"rechazado: {p.motivo_rechazo}",
                          creado_en=ahora_utc()))
    db.commit()
    return SolicitudOut(**perfil_out(p, u).model_dump(), correo=u.correo, telefono=u.telefono)
