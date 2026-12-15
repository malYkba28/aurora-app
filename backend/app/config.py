"""Configuración del backend. Los valores se leen del archivo .env."""

from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    # Conexión a MySQL. Ejemplo:
    # mysql+pymysql://aurora_app:CONTRASEÑA@127.0.0.1:3306/aurora?charset=utf8mb4
    database_url: str

    # Clave secreta para firmar los tokens de acceso. Mínimo 32 caracteres.
    # Genérala con:  python -c "import secrets; print(secrets.token_urlsafe(48))"
    jwt_secret: str = Field(min_length=32)

    access_token_minutos: int = 15
    refresh_token_dias: int = 30

    # Regla de negocio RF25
    edad_minima: int = 16
    edad_mayoria: int = 18


@lru_cache
def get_settings() -> Settings:
    return Settings()
