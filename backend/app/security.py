"""Contraseñas y tokens."""

import hashlib
import secrets
from datetime import datetime, timedelta, timezone

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerificationError

from .config import get_settings

_hasher = PasswordHasher()  # Argon2id con los parámetros recomendados por la librería

# Hash de una contraseña cualquiera, para que el login tarde lo mismo
# exista o no el usuario (evita adivinar qué correos están registrados).
_HASH_FALSO = _hasher.hash("contrasena-que-nadie-usa")


def ahora_utc() -> datetime:
    """Fecha y hora actual en UTC, sin zona (así se guarda en MySQL)."""
    return datetime.now(timezone.utc).replace(tzinfo=None)


def hashear_contrasena(contrasena: str) -> str:
    return _hasher.hash(contrasena)


def verificar_contrasena(contrasena: str, hash_guardado: str | None) -> bool:
    try:
        return _hasher.verify(hash_guardado or _HASH_FALSO, contrasena) and hash_guardado is not None
    except (VerificationError, InvalidHashError):
        return False


def crear_access_token(usuario_id: int, rol: str) -> str:
    s = get_settings()
    ahora = datetime.now(timezone.utc)
    datos = {
        "sub": str(usuario_id),
        "rol": rol,
        "iat": ahora,
        "exp": ahora + timedelta(minutes=s.access_token_minutos),
        "tipo": "access",
    }
    return jwt.encode(datos, s.jwt_secret, algorithm="HS256")


def leer_access_token(token: str) -> dict:
    """Devuelve los datos del token o lanza jwt.InvalidTokenError."""
    datos = jwt.decode(token, get_settings().jwt_secret, algorithms=["HS256"])
    if datos.get("tipo") != "access":
        raise jwt.InvalidTokenError("No es un token de acceso")
    return datos


def nuevo_refresh_token() -> tuple[str, str]:
    """Devuelve (token para el cliente, hash para guardar en la base)."""
    token = secrets.token_urlsafe(48)
    return token, hash_token(token)


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()
