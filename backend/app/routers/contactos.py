"""Contactos de confianza para el botón de emergencia (RF14, RF14b)."""

import re

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..cifrado import cifrar, descifrar
from ..config import get_settings
from ..db import get_db
from ..models import ContactoConfianza, Usuario
from .auth import usuario_actual

router = APIRouter(prefix="/contactos", tags=["Contactos de confianza"])

_TELEFONO = re.compile(r"^\+?[0-9]{10,15}$")


class ContactoIn(BaseModel):
    nombre: str = Field(min_length=2, max_length=100)
    telefono: str
    parentesco: str | None = Field(default=None, max_length=50)

    @field_validator("nombre")
    @classmethod
    def limpiar_nombre(cls, v: str) -> str:
        return " ".join(v.split())

    @field_validator("telefono")
    @classmethod
    def validar_telefono(cls, v: str) -> str:
        v = re.sub(r"[\s\-()]", "", v)
        if not _TELEFONO.match(v):
            raise ValueError("Teléfono inválido")
        return v


class ContactoOut(BaseModel):
    id: int
    nombre: str
    telefono: str
    parentesco: str | None


def _out(c: ContactoConfianza) -> ContactoOut:
    return ContactoOut(id=c.id, nombre=descifrar(c.nombre), telefono=descifrar(c.telefono), parentesco=c.parentesco)


def _obtener(db: Session, usuario: Usuario, contacto_id: int) -> ContactoConfianza:
    c = db.get(ContactoConfianza, contacto_id)
    if c is None or c.usuario_id != usuario.id:  # no revela si existe un contacto de otra persona
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Contacto no encontrado")
    return c


@router.get("", response_model=list[ContactoOut])
def listar(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[ContactoOut]:
    filas = db.scalars(
        select(ContactoConfianza).where(ContactoConfianza.usuario_id == usuario.id).order_by(ContactoConfianza.id)
    ).all()
    return [_out(c) for c in filas]


@router.post("", response_model=ContactoOut, status_code=status.HTTP_201_CREATED)
def agregar(datos: ContactoIn, usuario: Usuario = Depends(usuario_actual),
            db: Session = Depends(get_db)) -> ContactoOut:
    maximo = get_settings().max_contactos_confianza
    total = db.scalar(select(func.count()).select_from(ContactoConfianza)
                      .where(ContactoConfianza.usuario_id == usuario.id))
    if total >= maximo:
        raise HTTPException(status.HTTP_409_CONFLICT, f"Puedes tener hasta {maximo} contactos de confianza")
    c = ContactoConfianza(usuario_id=usuario.id, nombre=cifrar(datos.nombre), telefono=cifrar(datos.telefono),
                          parentesco=datos.parentesco)
    db.add(c)
    db.commit()
    db.refresh(c)
    return _out(c)


@router.put("/{contacto_id}", response_model=ContactoOut)
def editar(contacto_id: int, datos: ContactoIn, usuario: Usuario = Depends(usuario_actual),
           db: Session = Depends(get_db)) -> ContactoOut:
    c = _obtener(db, usuario, contacto_id)
    c.nombre, c.telefono, c.parentesco = cifrar(datos.nombre), cifrar(datos.telefono), datos.parentesco
    db.commit()
    return _out(c)


@router.delete("/{contacto_id}", status_code=status.HTTP_204_NO_CONTENT)
def borrar(contacto_id: int, usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> Response:
    db.delete(_obtener(db, usuario, contacto_id))
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
