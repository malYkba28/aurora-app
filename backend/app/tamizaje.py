"""Lógica del tamizaje (sin base de datos, para poder probarla aparte).

Reglas tomadas de "Protocolo clínico Aurora" y "Criterios de riesgo Aurora (borrador)".
El resultado es ORIENTATIVO (tamizaje, no diagnóstico) y no se le muestra al usuario como puntaje.
"""

from dataclasses import dataclass


@dataclass(frozen=True)
class PreguntaInfo:
    id: int
    orden: int
    tipo_respuesta: str  # escala_0_3 | si_no
    es_tamizaje_riesgo: bool
    es_agudeza: bool


def valor_valido(tipo: str, valor: int | None) -> bool:
    if tipo == "escala_0_3":
        return valor in (0, 1, 2, 3)
    if tipo == "si_no":
        return valor in (0, 1)
    return True


def hay_riesgo(preguntas: list[PreguntaInfo], respuestas: dict[int, int]) -> bool:
    """Positivo si alguna pregunta de riesgo (no de agudeza) tuvo respuesta distinta de 0."""
    return any(p.es_tamizaje_riesgo and not p.es_agudeza and respuestas.get(p.id, 0) > 0 for p in preguntas)


def faltantes(preguntas: list[PreguntaInfo], respuestas: dict[int, int]) -> list[int]:
    """Preguntas sin contestar. La de agudeza solo es obligatoria si el tamizaje salió positivo (ASQ)."""
    riesgo = hay_riesgo(preguntas, respuestas)
    return [p.orden for p in preguntas if p.id not in respuestas and (not p.es_agudeza or riesgo)]


def calificar(preguntas: list[PreguntaInfo], respuestas: dict[int, int]) -> tuple[int, str | None]:
    """Devuelve (puntaje de escala, resultado del tamizaje).

    Mapeo aprobado por el equipo clínico:
      - positivo_agudo     → riesgo muy alto (atención urgente)
      - positivo_no_agudo  → preguntas complementarias + contacto con psicólogo
      - negativo           → flujo normal
    El resultado es None si el cuestionario no tiene preguntas de riesgo (ej. GAD-7).
    """
    puntaje = sum(respuestas.get(p.id, 0) for p in preguntas if p.tipo_respuesta == "escala_0_3")
    if not any(p.es_tamizaje_riesgo for p in preguntas):
        return puntaje, None
    if not hay_riesgo(preguntas, respuestas):
        return puntaje, "negativo"
    agudo = any(p.es_agudeza and respuestas.get(p.id, 0) == 1 for p in preguntas)
    return puntaje, "positivo_agudo" if agudo else "positivo_no_agudo"


def interpretar_complementarias(r: dict[int, int]) -> tuple[str, str]:
    """Interpreta las preguntas complementarias (claves = orden 1..7). Devuelve (nivel, tipo).

    1 pensamientos de muerte o de hacerse daño · 2 pensamientos de quitarse la vida · 3 plan ·
    4 intención · 5 intento alguna vez · 6 intento en los últimos meses · 7 pensando en hacerse daño AHORA

    Reglas aprobadas: sí a la intención (4) o a "ahora" (7) → muy alto; pensamientos (2) sin plan ni
    intención → moderado.
    PENDIENTE de confirmar con el equipo clínico (se usa la regla aprobada "ante la duda, el nivel más alto"):
      - plan (3) sin intención → muy alto
      - intento en los últimos meses (6) → muy alto
      - intento alguna vez (5) sin nada más → moderado
    """
    si = {k for k, v in r.items() if v == 1}
    tipo = "intencion_suicida" if si & {2, 3, 4, 5, 6, 7} else ("pensamientos_muerte" if si else "ninguno")
    if si & {3, 4, 6, 7}:
        return "muy_alto", tipo if tipo != "ninguno" else "intencion_suicida"
    if si & {1, 2, 5}:
        return "moderado", tipo if tipo != "ninguno" else "pensamientos_muerte"
    return "sin_riesgo", "ninguno"


# Rangos de severidad estándar, SOLO como contexto orientativo para Rayito (nunca se muestran como diagnóstico)
_RANGOS = {
    "PHQ9_ASQ": [(20, "severos"), (15, "moderadamente severos"), (10, "moderados"), (5, "leves"), (0, "mínimos")],
    "GAD7": [(15, "severos"), (10, "moderados"), (5, "leves"), (0, "mínimos")],
}


def severidad(codigo: str, puntaje: int | None) -> str | None:
    if puntaje is None or codigo not in _RANGOS:
        return None
    return next(nombre for minimo, nombre in _RANGOS[codigo] if puntaje >= minimo)
