"""Modelos de las tablas que usa el backend.

Reflejan las tablas creadas por database/01_esquema_etapa1.sql.
El esquema real lo manda ese script: aquí no se crean tablas en producción.
"""

from datetime import date, datetime, time
from decimal import Decimal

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
    Numeric,
    SmallInteger,
    String,
    Text,
    Time,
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


class Tutor(Base):
    """Madre, padre o tutor de un usuario de 16 o 17 años (RF02)."""
    __tablename__ = "tutores"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"), unique=True)
    nombre_tutor: Mapped[bytes] = mapped_column(LargeBinary)  # [cifrado]
    telefono_tutor: Mapped[bytes | None] = mapped_column(LargeBinary)  # [cifrado]
    verificacion_ine_id: Mapped[int | None] = mapped_column(IdType)
    consentimiento_dado: Mapped[bool] = mapped_column(Boolean, default=False)
    consentimiento_en: Mapped[datetime | None] = mapped_column(DateTime)
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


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


MOTIVOS_REPORTE = ("no_ayudo", "incorrecta", "riesgosa", "otra")


class ReporteRespuesta(Base):
    """El usuario marca una respuesta de Rayito como mala o riesgosa (RF38)."""
    __tablename__ = "reportes_respuestas"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    mensaje_id: Mapped[int] = mapped_column(IdType, ForeignKey("mensajes_ia.id", ondelete="CASCADE"), unique=True)
    motivo: Mapped[str] = mapped_column(Enum(*MOTIVOS_REPORTE, name="motivo_reporte"))
    comentario: Mapped[bytes | None] = mapped_column(LargeBinary)  # [cifrado]
    revisado: Mapped[bool] = mapped_column(Boolean, default=False)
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
    aplicacion_id: Mapped[int | None] = mapped_column(
        IdType, ForeignKey("aplicaciones_cuestionario.id", ondelete="SET NULL"))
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


class Cuestionario(Base):
    __tablename__ = "cuestionarios"

    id: Mapped[int] = mapped_column(SmallInteger().with_variant(Integer, "sqlite"), primary_key=True,
                                    autoincrement=True)
    codigo: Mapped[str] = mapped_column(String(30))
    nombre: Mapped[str] = mapped_column(String(150))
    version: Mapped[str] = mapped_column(String(30))
    idioma: Mapped[str] = mapped_column(String(10), default="es-MX")
    fuente: Mapped[str | None] = mapped_column(String(255))
    activo: Mapped[bool] = mapped_column(Boolean, default=True)


class Pregunta(Base):
    __tablename__ = "preguntas"

    id: Mapped[int] = mapped_column(SmallInteger().with_variant(Integer, "sqlite"), primary_key=True,
                                    autoincrement=True)
    cuestionario_id: Mapped[int] = mapped_column(ForeignKey("cuestionarios.id"))
    orden: Mapped[int] = mapped_column(SmallInteger)
    texto: Mapped[str] = mapped_column(String(1000))
    tipo_respuesta: Mapped[str] = mapped_column(Enum("escala_0_3", "si_no", "texto", name="tipo_respuesta"))
    es_tamizaje_riesgo: Mapped[bool] = mapped_column(Boolean, default=False)
    es_agudeza: Mapped[bool] = mapped_column(Boolean, default=False)
    opciones: Mapped[list | None] = mapped_column(JSON)


class AplicacionCuestionario(Base):
    __tablename__ = "aplicaciones_cuestionario"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    cuestionario_id: Mapped[int] = mapped_column(ForeignKey("cuestionarios.id"))
    puntaje_total: Mapped[int | None] = mapped_column(SmallInteger)
    resultado_tamizaje: Mapped[str | None] = mapped_column(
        Enum("negativo", "positivo_no_agudo", "positivo_agudo", name="resultado_tamizaje"))
    iniciado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())
    terminado_en: Mapped[datetime | None] = mapped_column(DateTime)


class RespuestaCuestionario(Base):
    __tablename__ = "respuestas_cuestionario"

    aplicacion_id: Mapped[int] = mapped_column(
        IdType, ForeignKey("aplicaciones_cuestionario.id", ondelete="CASCADE"), primary_key=True)
    pregunta_id: Mapped[int] = mapped_column(ForeignKey("preguntas.id"), primary_key=True)
    valor: Mapped[int | None] = mapped_column(SmallInteger)
    texto: Mapped[bytes | None] = mapped_column(LargeBinary)  # [cifrado]


# ---------------- Etapa 2: psicólogos, agenda y citas (database/05_psicologos_y_citas.sql) ----------------

MODALIDADES = ("presencial", "videollamada", "ambas")


class Psicologo(Base):
    __tablename__ = "psicologos"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"), unique=True)
    cedula: Mapped[str] = mapped_column(String(20), unique=True)
    especialidad: Mapped[str] = mapped_column(String(80))
    descripcion: Mapped[str | None] = mapped_column(Text)
    precio_mxn: Mapped[Decimal] = mapped_column(Numeric(8, 2))
    modalidad: Mapped[str] = mapped_column(Enum(*MODALIDADES, name="modalidad_psi"))
    direccion_consultorio: Mapped[str | None] = mapped_column(String(255))
    municipio: Mapped[str | None] = mapped_column(String(80))
    duracion_cita_min: Mapped[int] = mapped_column(SmallInteger, default=50)
    estado: Mapped[str] = mapped_column(
        Enum("pendiente", "aprobado", "rechazado", "suspendido", name="estado_psi"), default="pendiente")
    motivo_rechazo: Mapped[str | None] = mapped_column(String(255))
    datos_bancarios: Mapped[bytes | None] = mapped_column(LargeBinary)  # [cifrado]
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Disponibilidad(Base):
    __tablename__ = "disponibilidad"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    psicologo_id: Mapped[int] = mapped_column(IdType, ForeignKey("psicologos.id", ondelete="CASCADE"))
    dia_semana: Mapped[int] = mapped_column(SmallInteger)  # 0 = lunes
    hora_inicio: Mapped[time] = mapped_column(Time)
    hora_fin: Mapped[time] = mapped_column(Time)


class DiaBloqueado(Base):
    __tablename__ = "dias_bloqueados"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    psicologo_id: Mapped[int] = mapped_column(IdType, ForeignKey("psicologos.id", ondelete="CASCADE"))
    fecha_inicio: Mapped[date] = mapped_column(Date)
    fecha_fin: Mapped[date] = mapped_column(Date)
    motivo: Mapped[str | None] = mapped_column(String(120))


RAZONES_RECHAZO = ("agenda_llena", "fuera_especialidad", "conflicto_interes", "otra")


class RelacionPaciente(Base):
    __tablename__ = "relacion_paciente"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    psicologo_id: Mapped[int] = mapped_column(IdType, ForeignKey("psicologos.id", ondelete="CASCADE"))
    estado: Mapped[str] = mapped_column(
        Enum("pendiente", "activa", "rechazada", "terminada", name="estado_rel"), default="pendiente")
    razon_rechazo: Mapped[str | None] = mapped_column(Enum(*RAZONES_RECHAZO, name="razon_rechazo"))
    explicacion: Mapped[str | None] = mapped_column(String(255))
    permiso_animo: Mapped[bool] = mapped_column(Boolean, default=False)
    permiso_chats: Mapped[bool] = mapped_column(Boolean, default=False)
    chat_paciente: Mapped[bool] = mapped_column(Boolean, default=False)  # RF29: ambos aceptan el chat
    chat_psicologo: Mapped[bool] = mapped_column(Boolean, default=False)
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Cita(Base):
    __tablename__ = "citas"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    psicologo_id: Mapped[int] = mapped_column(IdType, ForeignKey("psicologos.id", ondelete="CASCADE"))
    inicio: Mapped[datetime] = mapped_column(DateTime)  # UTC
    fin: Mapped[datetime] = mapped_column(DateTime)  # UTC
    modalidad: Mapped[str] = mapped_column(Enum("presencial", "videollamada", name="modalidad_cita"))
    estado: Mapped[str] = mapped_column(
        Enum("agendada", "cancelada", "completada", "no_se_presento", name="estado_cita"), default="agendada")
    cancelada_por: Mapped[str | None] = mapped_column(Enum("usuario", "psicologo", name="cancelada_por"))
    cancelada_en: Mapped[datetime | None] = mapped_column(DateTime)
    precio_mxn: Mapped[Decimal] = mapped_column(Numeric(8, 2))
    pago_estado: Mapped[str] = mapped_column(
        Enum("sin_pago", "pendiente", "pagado", "reembolsado", name="pago_estado"), default="sin_pago")
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Calificacion(Base):
    __tablename__ = "calificaciones"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    cita_id: Mapped[int] = mapped_column(IdType, ForeignKey("citas.id", ondelete="CASCADE"), unique=True)
    estrellas: Mapped[int] = mapped_column(SmallInteger)
    comentario: Mapped[str | None] = mapped_column(String(500))
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class NotaSesion(Base):
    __tablename__ = "notas_sesion"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    cita_id: Mapped[int] = mapped_column(IdType, ForeignKey("citas.id", ondelete="CASCADE"), unique=True)
    psicologo_id: Mapped[int] = mapped_column(IdType, ForeignKey("psicologos.id", ondelete="CASCADE"))
    texto: Mapped[bytes] = mapped_column(LargeBinary)  # [cifrado]
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


# ---------------- Etapa 3: Soles, logros, minijuegos y accesorios (database/06_soles_logros_juegos.sql) ----------------

class MovimientoSoles(Base):
    __tablename__ = "movimientos_soles"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    cantidad: Mapped[int] = mapped_column(Integer)
    motivo: Mapped[str] = mapped_column(String(60))
    referencia: Mapped[str | None] = mapped_column(String(60))
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Partida(Base):
    __tablename__ = "partidas"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    juego: Mapped[str] = mapped_column(String(30))
    segundos: Mapped[int] = mapped_column(Integer)
    soles_ganados: Mapped[int] = mapped_column(Integer, default=0)
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class LogroUsuario(Base):
    __tablename__ = "logros_usuario"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    codigo: Mapped[str] = mapped_column(String(40))
    obtenido_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Inventario(Base):
    __tablename__ = "inventario"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    cosmetico: Mapped[str] = mapped_column(String(40))
    como: Mapped[str] = mapped_column(Enum("soles", "logro", "evento", "pago", name="como_obtuvo"))
    obtenido_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Gratitud(Base):
    __tablename__ = "gratitud"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    texto: Mapped[bytes] = mapped_column(LargeBinary)  # [cifrado]
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


# ---------------- Etapa 4: chat psicólogo-paciente y notificaciones (database/07_chat_psicologo_notificaciones.sql) ----

class MensajePsicologo(Base):
    __tablename__ = "mensajes_psicologo"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    relacion_id: Mapped[int] = mapped_column(IdType, ForeignKey("relacion_paciente.id", ondelete="CASCADE"))
    emisor: Mapped[str] = mapped_column(Enum("paciente", "psicologo", name="emisor_psi"))
    texto: Mapped[bytes] = mapped_column(LargeBinary)  # [cifrado]
    marcado: Mapped[bool] = mapped_column(Boolean, default=False)
    motivo: Mapped[str | None] = mapped_column(String(80))
    revisado: Mapped[bool] = mapped_column(Boolean, default=False)
    leido_en: Mapped[datetime | None] = mapped_column(DateTime)
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


TIPOS_NOTIFICACION = ("registrar_animo", "recordatorio", "sistema", "cita", "mensaje", "psicologo")


class Notificacion(Base):
    __tablename__ = "notificaciones"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    tipo: Mapped[str] = mapped_column(Enum(*TIPOS_NOTIFICACION, name="tipo_notificacion"))
    titulo: Mapped[str] = mapped_column(String(150))
    cuerpo: Mapped[str] = mapped_column(String(500))
    enviada_en: Mapped[datetime | None] = mapped_column(DateTime)
    leida_en: Mapped[datetime | None] = mapped_column(DateTime)
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class Soporte(Base):
    """Mensajes a soporte (RF47). database/08_soporte.sql"""
    __tablename__ = "soporte"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    usuario_id: Mapped[int] = mapped_column(IdType, ForeignKey("usuarios.id", ondelete="CASCADE"))
    tema: Mapped[str] = mapped_column(Enum("cuenta", "citas", "pagos", "app", "seguridad", "otro", name="tema_soporte"))
    mensaje: Mapped[bytes] = mapped_column(LargeBinary)  # [cifrado]
    respuesta: Mapped[bytes | None] = mapped_column(LargeBinary)  # [cifrado]
    estado: Mapped[str] = mapped_column(Enum("abierto", "respondido", "cerrado", name="estado_soporte"),
                                        default="abierto")
    respondido_en: Mapped[datetime | None] = mapped_column(DateTime)
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())


class IntentoLogin(Base):
    """Intentos de inicio de sesión para limitar los fallidos. database/09_intentos_login.sql"""
    __tablename__ = "intentos_login"

    id: Mapped[int] = mapped_column(IdType, primary_key=True, autoincrement=True)
    cuenta: Mapped[str] = mapped_column(String(64))
    ip: Mapped[str] = mapped_column(String(64))
    exito: Mapped[bool] = mapped_column(Boolean, default=False)
    creado_en: Mapped[datetime] = mapped_column(DateTime, server_default=func.now())
