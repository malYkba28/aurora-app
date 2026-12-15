"""Modelos de las tablas que usa el backend.

Reflejan las tablas creadas por database/01_esquema_etapa1.sql.
El esquema real lo manda ese script: aquí no se crean tablas en producción.
"""

from datetime import date, datetime

from sqlalchemy import BigInteger, Boolean, Date, DateTime, Enum, ForeignKey, Integer, String, func
from sqlalchemy.orm import Mapped, mapped_column

from .db import Base

# BIGINT en MySQL; INTEGER en SQLite (solo para las pruebas automáticas)
IdType = BigInteger().with_variant(Integer, "sqlite")


class Usuario(Base):
    __tablename__ = "usuarios"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    nombre: Mapped[str] = mapped_column(String(100))
    correo: Mapped[str | None] = mapped_column(String(254), unique=True)
    telefono: Mapped[str | None] = mapped_column(String(20), unique=True)
    contrasena_hash: Mapped[str | None] = mapped_column(String(255))
    fecha_nacimiento: Mapped[date] = mapped_column(Date)
    rol: Mapped[str] = mapped_column(Enum("usuario", "psicologo", "admin", name="rol"), default="usuario")
    dos_pasos_activo: Mapped[bool] = mapped_column(Boolean, default=False)
    ine_verificada: Mapped[bool] = mapped_column(Boolean, default=False)
    acepto_terminos_en: Mapped[datetime | None] = mapped_column(DateTime)
    acepto_privacidad_en: Mapped[datetime | None] = mapped_column(DateTime)
    estado: Mapped[str] = mapped_column(
        Enum("activo", "suspendido", "borrado", name="estado_usuario"), default="activo"
    )
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Sesion(Base):
    __tablename__ = "sesiones"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    token_hash: Mapped[str] = mapped_column(String(64), unique=True)
    dispositivo: Mapped[str | None] = mapped_column(String(100))
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())
    expira_en: Mapped[datetime] = mapped_column(DateTime)
    revocado_en: Mapped[datetime | None] = mapped_column(DateTime)
