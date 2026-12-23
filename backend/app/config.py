"""Configuración del backend. Los valores se leen del archivo .env."""

import os
from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


# Archivo de configuración: .env, o el que diga AURORA_ENV_FILE (por ejemplo .env.pruebas o .env.produccion).
ARCHIVO_ENV = os.environ.get("AURORA_ENV_FILE", ".env")


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=ARCHIVO_ENV, env_file_encoding="utf-8", extra="ignore")

    # desarrollo | pruebas | produccion. En producción el servidor revisa que todo esté listo antes de arrancar.
    entorno: str = Field(default="desarrollo", pattern="^(desarrollo|pruebas|produccion)$")

    # Conexión a MySQL. Ejemplo:
    # mysql+pymysql://aurora_app:CONTRASEÑA@127.0.0.1:3306/aurora?charset=utf8mb4
    database_url: str

    # Clave secreta para firmar los tokens de acceso. Mínimo 32 caracteres.
    # Genérala con:  python -c "import secrets; print(secrets.token_urlsafe(48))"
    jwt_secret: str = Field(min_length=32)

    # Llave para cifrar los datos sensibles (AES-256). 32 bytes en base64.
    # Genérala con:
    #   python -c "import os,base64; print(base64.urlsafe_b64encode(os.urandom(32)).decode())"
    # ¡Si se pierde, los datos cifrados ya no se pueden leer! Guárdala en un lugar seguro.
    data_encryption_key: str = Field(min_length=40)

    # API de Claude (chat con Rayito). Sin clave, el chat responde 503.
    anthropic_api_key: str | None = None
    modelo_chat: str = "claude-haiku-5-5"
    modelo_riesgo: str = "claude-sonnet-5-5"

    # Línea de crisis que muestra la app. PENDIENTE de confirmar el número oficial.
    linea_crisis_nombre: str = "Línea de crisis (pendiente de confirmar)"
    linea_crisis_telefono: str | None = None

    access_token_minutos: int = 15
    refresh_token_dias: int = 30

    # Regla de negocio RF25
    edad_minima: int = 16
    edad_mayoria: int = 18

    # Mientras no esté conectado el proveedor de verificación de INE, en DESARROLLO se puede poner
    # REQUERIR_INE=false para que el registro no se quede detenido en ese paso. En producción: true.
    requerir_ine: bool = True
    # Igual para el cuestionario inicial mientras no se carguen los textos oficiales (solo desarrollo).
    requerir_cuestionario: bool = True

    # Orígenes permitidos para la versión web de la app (CORS), separados por coma.
    # En desarrollo se permite cualquier puerto de localhost / 127.0.0.1.
    cors_origenes: str = ""

    # Límites (RF43, RF14b)
    mensajes_gratis_por_dia: int = 20
    max_contactos_confianza: int = 5
    # Etapa 2: agenda. La disponibilidad de los psicólogos se escribe en esta zona horaria.
    zona_horaria: str = "America/Mazatlan"  # Nayarit
    anticipacion_minima_horas: int = 2  # no se agenda con menos tiempo
    dias_agenda: int = 30  # hasta cuántos días adelante se puede agendar
    horas_cancelacion_con_reembolso: int = 1  # RF44
    # Seguridad del inicio de sesión: intentos fallidos permitidos en la ventana de minutos.
    max_intentos_por_cuenta: int = 5
    max_intentos_por_ip: int = 20
    minutos_bloqueo_login: int = 15


def problemas_de_produccion(s: Settings) -> list[str]:
    """Lo que falta para poder abrir el servidor al público. Vacío = listo."""
    p = []
    if not s.requerir_ine:
        p.append("REQUERIR_INE debe ser true")
    if not s.requerir_cuestionario:
        p.append("REQUERIR_CUESTIONARIO debe ser true")
    if not s.linea_crisis_telefono:
        p.append("falta LINEA_CRISIS_TELEFONO (número oficial de la línea de crisis)")
    if "pendiente" in s.linea_crisis_nombre.lower():
        p.append("LINEA_CRISIS_NOMBRE todavía dice 'pendiente'")
    origenes = [o.strip() for o in s.cors_origenes.split(",") if o.strip()]
    if any(o == "*" or "localhost" in o or "127.0.0.1" in o or o.startswith("http://") for o in origenes):
        p.append("CORS_ORIGENES solo debe tener dominios https reales (sin localhost ni *)")
    if "prueba" in s.database_url or "test" in s.database_url.rsplit("/", 1)[-1]:
        p.append("DATABASE_URL apunta a una base de pruebas")
    if "root" in s.database_url.split("@")[0]:
        p.append("DATABASE_URL no debe usar el usuario root de MySQL")
    return p


@lru_cache
def get_settings() -> Settings:
    return Settings()
