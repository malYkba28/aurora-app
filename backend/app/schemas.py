"""Datos que entran y salen de la API."""

import re
from datetime import date

from pydantic import BaseModel, EmailStr, Field, field_validator, model_validator

_TELEFONO = re.compile(r"^\+?[0-9]{10,15}$")


class RegistroIn(BaseModel):
    nombre: str = Field(min_length=2, max_length=100)
    correo: EmailStr | None = None
    telefono: str | None = Field(default=None, description="10 a 15 dígitos, opcionalmente con +")
    contrasena: str = Field(min_length=8, max_length=128)
    fecha_nacimiento: date

    @field_validator("nombre")
    @classmethod
    def limpiar_nombre(cls, v: str) -> str:
        v = " ".join(v.split())
        if len(v) < 2:
            raise ValueError("El nombre es demasiado corto")
        return v

    @field_validator("correo")
    @classmethod
    def correo_minusculas(cls, v: str | None) -> str | None:
        return v.lower() if v else v

    @field_validator("telefono")
    @classmethod
    def validar_telefono(cls, v: str | None) -> str | None:
        if v is None:
            return v
        v = re.sub(r"[\s\-()]", "", v)
        if not _TELEFONO.match(v):
            raise ValueError("Teléfono inválido")
        return v

    @field_validator("contrasena")
    @classmethod
    def contrasena_segura(cls, v: str) -> str:
        if not (re.search(r"[A-Za-z]", v) and re.search(r"[0-9]", v)):
            raise ValueError("La contraseña debe tener al menos una letra y un número")
        return v

    @model_validator(mode="after")
    def correo_o_telefono(self):
        if not self.correo and not self.telefono:
            raise ValueError("Se necesita un correo o un teléfono")
        return self


class LoginIn(BaseModel):
    usuario: str = Field(description="Correo o teléfono")
    contrasena: str
    dispositivo: str | None = Field(default=None, max_length=100)


class RefreshIn(BaseModel):
    refresh_token: str


class TokensOut(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expira_en_segundos: int


class UsuarioOut(BaseModel):
    id: int
    nombre: str
    correo: str | None
    telefono: str | None
    rol: str
    ine_verificada: bool
    es_menor: bool = Field(description="True si tiene 16 o 17 años: necesita permiso e INE del tutor")

    model_config = {"from_attributes": True}
