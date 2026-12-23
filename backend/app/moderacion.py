"""Revisión automática del chat psicólogo-paciente (RF29).

No bloquea el mensaje: lo marca para que el desarrollador lo revise. El desarrollador solo ve
los mensajes marcados (RF29, RF40). Las reglas son simples a propósito y se pueden ajustar.
"""

import re
import unicodedata

_TELEFONO = re.compile(r"(?:\+?\d[\s\-.()]*){10,}")
_CORREO = re.compile(r"[\w.+-]+@[\w-]+\.[\w.]+")
_REDES = re.compile(r"(?:^|\s)@[A-Za-z0-9_.]{3,}|\b(?:whats(?:app)?|wsp|telegram|instagram|facebook|tiktok|snapchat)\b")
_DINERO_FUERA = re.compile(
    r"\b(?:transferencia|transfiere(?:me)?|deposit(?:a|o|ame)|clabe|oxxo|efectivo|pago (?:por )?fuera|"
    r"pagame directo|paypal|cuenta bancaria)\b")
_OFENSAS = re.compile(r"\b(?:idiota|estupid[oa]|imbecil|pendej[oa]|tont[oa] de|inutil|maldit[oa])\b")
_SEXUAL = re.compile(r"\b(?:sexo|sexual|desnud[oa]s?|nudes|fotos? intimas?|cita romantica|novi[oa] mi[oa])\b")


def _normal(texto: str) -> str:
    t = unicodedata.normalize("NFD", texto.lower())
    return "".join(c for c in t if unicodedata.category(c) != "Mn")


def revisar(texto: str) -> str | None:
    """Devuelve el motivo si el mensaje debe revisarse, o None si está bien."""
    t = _normal(texto)
    if _TELEFONO.search(t) or _CORREO.search(t) or _REDES.search(t):
        return "datos de contacto fuera de la app"
    if _DINERO_FUERA.search(t):
        return "pago fuera de la app"
    if _SEXUAL.search(t):
        return "contenido sexual o romántico"
    if _OFENSAS.search(t):
        return "lenguaje ofensivo"
    return None
