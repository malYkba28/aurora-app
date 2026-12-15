"""Modelos de las tablas que usa el backend.

Reflejan las tablas creadas por database/01_esquema_etapa1.sql.
El esquema real lo manda ese script: aquí no se crean tablas en producción.
"""

from datetime import date, datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    Date,
    DateTime,
    Enum,
    ForeignKey,
    Integer,
    JSON,
    LargeBinary,
    SmallInteger,
    String,
    func,
)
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


class RegistroAnimo(Base):
    __tablename__ = "registros_animo"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    valor: Mapped[int] = mapped_column(SmallInteger)
    nota: Mapped[bytes | None] = mapped_column(LargeBinary)  # [cifrado]
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class ContactoConfianza(Base):
    __tablename__ = "contactos_confianza"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    nombre: Mapped[bytes] = mapped_column(LargeBinary)  # [cifrado]
    telefono: Mapped[bytes] = mapped_column(LargeBinary)  # [cifrado]
    parentesco: Mapped[str | None] = mapped_column(String(50))
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


NIVELES_RIESGO = ("sin_riesgo", "moderado", "muy_alto")
TIPOS_RIESGO = ("ninguno", "pensamientos_muerte", "autolesiones", "intencion_suicida", "dano_otros")


class Conversacion(Base):
    __tablename__ = "conversaciones"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    iniciada_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class MensajeIA(Base):
    __tablename__ = "mensajes_ia"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    conversacion_id: Mapped[int] = mapped_column(IdType, ForeignKey("conversaciones.id", ondelete="CASCADE"))
    emisor: Mapped[str] = mapped_column(Enum("usuario", "rayito", name="emisor"))
    contenido: Mapped[bytes] = mapped_column(LargeBinary)  # [cifrado]
    nivel_riesgo: Mapped[str | None] = mapped_column(Enum(*NIVELES_RIESGO, name="nivel_riesgo"))
    tipo_riesgo: Mapped[str | None] = mapped_column(Enum(*TIPOS_RIESGO, name="tipo_riesgo"))
    modelo: Mapped[str | None] = mapped_column(String(50))
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Alerta(Base):
    __tablename__ = "alertas"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int | None] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="SET NULL"))
    origen: Mapped[str] = mapped_column(Enum("bot", "boton", "cuestionario", "psicologo", name="origen"))
    nivel: Mapped[str] = mapped_column(Enum("moderado", "muy_alto", name="nivel_alerta"))
    tipo_riesgo: Mapped[str] = mapped_column(
        Enum("pensamientos_muerte", "autolesiones", "intencion_suicida", "dano_otros", "no_especificado",
             name="tipo_alerta"),
        default="no_especificado",
    )
    mensaje_id: Mapped[int | None] = mapped_column(IdType, ForeignKey("mensajes_ia.id", ondelete="SET NULL"))
    consentimiento_usuario: Mapped[bool | None] = mapped_column(Boolean)
    ubicacion: Mapped[bytes | None] = mapped_column(LargeBinary)  # [cifrado]
    estado: Mapped[str] = mapped_column(
        Enum("creada", "enviada", "atendida", "cerrada", "fallida", name="estado_alerta"), default="creada"
    )
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class AlertaDestino(Base):
    __tablename__ = "alertas_destinos"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    alerta_id: Mapped[int] = mapped_column(IdType, ForeignKey("alertas.id", ondelete="CASCADE"))
    destino: Mapped[str] = mapped_column(
        Enum("linea_crisis", "autoridades", "psicologo", "contacto_confianza", name="destino")
    )
    contacto_id: Mapped[int | None] = mapped_column(
        IdType, ForeignKey("contactos_confianza.id", ondelete="SET NULL")
    )
    medio: Mapped[str] = mapped_column(Enum("llamada", "sms", "notificacion", "correo", name="medio"))
    estado: Mapped[str] = mapped_column(Enum("pendiente", "enviado", "fallido", name="estado_destino"),
                                        default="pendiente")


class UsoDiario(Base):
    __tablename__ = "uso_diario"

    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"),
                                            primary_key=True)
    fecha: Mapped[date] = mapped_column(Date, primary_key=True)
    mensajes_enviados: Mapped[int] = mapped_column(SmallInteger, default=0)
    minutos_juego: Mapped[int] = mapped_column(SmallInteger, default=0)


class Avatar(Base):
    __tablename__ = "avatares"

    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"), primary_key=True)
    tipo_base: Mapped[str] = mapped_column(Enum("persona", "emoji", "animal", "objeto", name="tipo_avatar"))
    configuracion: Mapped[dict] = mapped_column(JSON)
    actualizado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now(), onupdate=func.now())


class BitacoraAcceso(Base):
    __tablename__ = "bitacora_accesos"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    quien_usuario_id: Mapped[int | None] = mapped_column(IdType)
    accion: Mapped[str] = mapped_column(Enum("leer", "crear", "modificar", "borrar", "exportar", name="accion"))
    recurso: Mapped[str] = mapped_column(String(50))
    recurso_id: Mapped[int | None] = mapped_column(IdType)
    titular_usuario_id: Mapped[int | None] = mapped_column(IdType)
    motivo: Mapped[str | None] = mapped_column(String(255))
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())
