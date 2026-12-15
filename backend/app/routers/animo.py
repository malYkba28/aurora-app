"""Registro del estado de ánimo con 5 caritas (RF06)."""

from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..cifrado import cifrar, descifrar
from ..db import get_db
from ..models import RegistroAnimo, Usuario
from ..security import ahora_utc
from .auth import usuario_actual

router = APIRouter(prefix="/animo", tags=["Estado de ánimo"])

CARITAS = {1: "muy mal", 2: "mal", 3: "normal", 4: "bien", 5: "muy bien"}


class AnimoIn(BaseModel):
    valor: int = Field(ge=1, le=5, description="1 muy mal, 2 mal, 3 normal, 4 bien, 5 muy bien")
    nota: str | None = Field(default=None, max_length=1000)


class AnimoOut(BaseModel):
    id: int
    valor: int
    etiqueta: str
    nota: str | None
    creado_en: datetime


class ResumenAnimo(BaseModel):
    dias: int
    registros: int
    promedio: float | None
    ultimo: AnimoOut | None


def _out(r: RegistroAnimo) -> AnimoOut:
    return AnimoOut(id=r.id, valor=r.valor, etiqueta=CARITAS[r.valor], nota=descifrar(r.nota), creado_en=r.creado_en)


@router.post("", response_model=AnimoOut, status_code=status.HTTP_201_CREATED)
def registrar_animo(datos: AnimoIn, usuario: Usuario = Depends(usuario_actual),
                    db: Session = Depends(get_db)) -> AnimoOut:
    nota = datos.nota.strip() if datos.nota else None
    r = RegistroAnimo(usuario_id=usuario.id, valor=datos.valor, nota=cifrar(nota) if nota else None,
                      creado_en=ahora_utc())
    db.add(r)
    db.commit()
    db.refresh(r)
    return _out(r)


def _desde(dias: int) -> datetime:
    return ahora_utc() - timedelta(days=dias)


@router.get("", response_model=list[AnimoOut])
def historial(dias: int = Query(30, ge=1, le=365), usuario: Usuario = Depends(usuario_actual),
              db: Session = Depends(get_db)) -> list[AnimoOut]:
    """Registros de los últimos `dias` días, del más reciente al más antiguo (pantalla "Mi ánimo")."""
    filas = db.scalars(
        select(RegistroAnimo)
        .where(RegistroAnimo.usuario_id == usuario.id, RegistroAnimo.creado_en >= _desde(dias))
        .order_by(RegistroAnimo.creado_en.desc(), RegistroAnimo.id.desc())
    ).all()
    return [_out(r) for r in filas]


@router.get("/resumen", response_model=ResumenAnimo)
def resumen(dias: int = Query(7, ge=1, le=365), usuario: Usuario = Depends(usuario_actual),
            db: Session = Depends(get_db)) -> ResumenAnimo:
    filas = db.scalars(
        select(RegistroAnimo)
        .where(RegistroAnimo.usuario_id == usuario.id, RegistroAnimo.creado_en >= _desde(dias))
        .order_by(RegistroAnimo.creado_en.desc(), RegistroAnimo.id.desc())
    ).all()
    promedio = round(sum(r.valor for r in filas) / len(filas), 2) if filas else None
    return ResumenAnimo(dias=dias, registros=len(filas), promedio=promedio, ultimo=_out(filas[0]) if filas else None)
