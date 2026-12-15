"""Cifrado de datos sensibles con AES-256-GCM.

Formato de lo que se guarda en la base:  versión (1 byte) + nonce (12 bytes) + texto cifrado.
MySQL nunca recibe el texto en claro.
"""

import base64
import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from .config import get_settings

_VERSION = b"\x01"


def _llave() -> bytes:
    llave = base64.urlsafe_b64decode(get_settings().data_encryption_key)
    if len(llave) != 32:
        raise ValueError("DATA_ENCRYPTION_KEY debe ser de 32 bytes en base64")
    return llave


def cifrar(texto: str) -> bytes:
    nonce = os.urandom(12)
    return _VERSION + nonce + AESGCM(_llave()).encrypt(nonce, texto.encode("utf-8"), None)


def descifrar(datos: bytes | None) -> str | None:
    if datos is None:
        return None
    if datos[:1] != _VERSION:
        raise ValueError("Formato de cifrado desconocido")
    nonce, cifrado = datos[1:13], datos[13:]
    return AESGCM(_llave()).decrypt(nonce, cifrado, None).decode("utf-8")
