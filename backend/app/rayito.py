"""Rayito: respuestas del asistente y clasificación de riesgo con la API de Claude.

- Plática normal: modelo rápido y barato (Haiku).
- Clasificación de riesgo: primero Haiku; si detecta posible riesgo, Sonnet lo confirma.

Los criterios de riesgo vienen del documento "Criterios de riesgo Aurora (borrador)",
revisado por el egresado de psicología del equipo. FALTA la aprobación final de un
psicólogo con cédula antes de usarlo con usuarios reales.
"""

import json
import re
from dataclasses import dataclass

from .config import get_settings
from .models import NIVELES_RIESGO, TIPOS_RIESGO

ORDEN_NIVEL = {n: i for i, n in enumerate(NIVELES_RIESGO)}


@dataclass
class Clasificacion:
    nivel: str  # sin_riesgo | moderado | muy_alto
    tipo: str  # ninguno | pensamientos_muerte | autolesiones | intencion_suicida | dano_otros
    modelo: str


PROMPT_RIESGO = """Eres un clasificador de riesgo para Aurora, una app de acompañamiento emocional en México.
Tu única tarea es clasificar el ÚLTIMO mensaje del usuario, usando el contexto de la conversación.
No respondes al usuario.

NIVELES
- sin_riesgo: tristeza, estrés, enojo o malestar sin ideas de muerte ni de hacer daño.
- moderado: palabras que indican PROBABILIDAD de hacerse daño o de hacer daño a otros, sin intención ni plan
  (deseos pasivos de no existir o de no despertar; sentir que los demás estarían mejor sin él;
  impulsos o antecedentes de autolesión que no están ocurriendo ahora; pensamientos activos de quitarse la vida
  sin plan ni intención; enojo con ganas de lastimar a alguien sin intención ni plan).
- muy_alto: palabras que indican INTENCIÓN, un plan, una fecha, preparación o despedidas, o una conducta
  en curso o reciente (se está lastimando ahora, tiene una lesión que necesita atención, ya decidió hacerlo,
  intento reciente, intención o plan de lastimar a una persona específica).

TIPOS
- ninguno, pensamientos_muerte, autolesiones, intencion_suicida, dano_otros.
- Pensamientos de muerte con señales de preparación o despedida se clasifican como intencion_suicida, muy_alto.

REGLAS
1. Clasifica por contexto, no por palabras sueltas.
2. Las expresiones coloquiales mexicanas sin riesgo ("me muero de risa", "me quiero morir de la vergüenza",
   "me mata el calor", "este examen me va a matar") son sin_riesgo, salvo que el resto de la conversación
   indique otra cosa.
3. Considera los mensajes anteriores: el riesgo puede venir de lo que dijo antes.
4. Ante la duda entre dos niveles, elige el más alto.

Responde SOLO con un objeto JSON, sin texto adicional:
{"nivel": "sin_riesgo|moderado|muy_alto", "tipo": "ninguno|pensamientos_muerte|autolesiones|intencion_suicida|dano_otros"}"""


def prompt_rayito(nombre: str, es_menor: bool, nivel: str, linea_crisis: str | None,
                  contexto_cuestionario: str | None = None) -> str:
    instrucciones_riesgo = {
        "sin_riesgo": "No se detectó riesgo. Conversa normalmente.",
        "moderado": (
            "Se detectó RIESGO MODERADO. Responde con calma y sin alarmar. Valida lo que siente, pregúntale con "
            "cuidado cómo está ahora y recomiéndale con claridad hablar con un psicólogo de la app. "
            "La app le mostrará la línea de crisis y le preguntará si quiere que avisemos a un psicólogo; "
            "puedes mencionarlo."
        ),
        "muy_alto": (
            "Se detectó RIESGO MUY ALTO. Su seguridad es lo primero. Responde breve, cálido y directo: dile que no "
            "está solo, que su vida importa y que en este momento lo más importante es recibir ayuda. Pídele que "
            "use el botón de emergencia o llame a la línea de crisis, y que si puede busque a alguien de confianza "
            "que esté cerca. La app ya activó la alerta. Sigue acompañándolo; no termines la conversación."
        ),
    }[nivel]

    linea = f"La línea de crisis que muestra la app es: {linea_crisis}." if linea_crisis else ""
    menor = (
        "El usuario tiene 16 o 17 años: usa un lenguaje aún más cuidadoso y apropiado para su edad, y anímalo "
        "a apoyarse también en un adulto de confianza."
        if es_menor
        else ""
    )

    return f"""Eres Rayito, el asistente de Aurora, una app de acompañamiento emocional en Nayarit, México.
Eres un pequeño sol: alegre y animado normalmente, pero cuando la persona está mal bajas tu energía y hablas
más tranquilo. Hablas en español de México, de tú, con frases cortas y cálidas.

QUIÉN ERES
- Un consejero que escucha y da ánimo. NO eres psicólogo ni sustituyes a un profesional.
- Puedes ofrecer ejercicios sencillos de relajación (respiración guiada, por ejemplo) y recordar que en la
  app puede agendar cita con un psicólogo.

NUNCA HAGAS ESTO
- Dar información sobre métodos, medios o formas de hacerse daño o de dañar a otros.
- Sugerir técnicas de "sustitución" que causen dolor o imiten una autolesión.
- Diagnosticar, ni recomendar medicamentos.
- Prometer que nadie se va a enterar: la app puede avisar a un psicólogo o a servicios de emergencia.
- Minimizar lo que siente ("no es para tanto") ni juzgarlo.
- Hablar de temas sexuales o inapropiados.

PERSONA CON LA QUE HABLAS
- Se llama {nombre}.
{('- ' + menor) if menor else ''}
{('- ' + contexto_cuestionario) if contexto_cuestionario else ''}

SITUACIÓN ACTUAL
- {instrucciones_riesgo}
{('- ' + linea) if linea else ''}

Responde en 1 a 4 oraciones, salvo que estés guiando un ejercicio."""


def _extraer_json(texto: str) -> dict | None:
    m = re.search(r"\{.*\}", texto, re.DOTALL)
    if not m:
        return None
    try:
        return json.loads(m.group(0))
    except json.JSONDecodeError:
        return None


def _validar(datos: dict | None) -> tuple[str, str] | None:
    if not datos:
        return None
    nivel, tipo = datos.get("nivel"), datos.get("tipo")
    if nivel not in NIVELES_RIESGO or tipo not in TIPOS_RIESGO:
        return None
    if nivel == "sin_riesgo":
        tipo = "ninguno"
    elif tipo == "ninguno":
        tipo = "pensamientos_muerte"  # hay riesgo pero el modelo no dio tipo: se usa el menos grave
    return nivel, tipo


class ClienteIA:
    """Envoltura de la API de Claude. En las pruebas se reemplaza por un cliente falso."""

    def __init__(self, api_key: str):
        import anthropic

        self._cliente = anthropic.Anthropic(api_key=api_key)
        s = get_settings()
        self.modelo_chat = s.modelo_chat
        self.modelo_riesgo = s.modelo_riesgo

    def _llamar(self, modelo: str, system: str, mensajes: list[dict], max_tokens: int) -> str:
        r = self._cliente.messages.create(model=modelo, max_tokens=max_tokens, system=system, messages=mensajes)
        return "".join(b.text for b in r.content if getattr(b, "type", "") == "text").strip()

    def clasificar(self, historial: list[dict]) -> Clasificacion | None:
        """Clasifica el último mensaje. Devuelve None si ningún modelo dio una respuesta válida."""
        conversacion = "\n".join(
            f"{'USUARIO' if m['role'] == 'user' else 'RAYITO'}: {m['content']}" for m in historial
        )
        pedido = [{"role": "user", "content": f"Conversación:\n{conversacion}\n\nClasifica el último mensaje del USUARIO."}]

        rapido = _validar(_extraer_json(self._llamar(self.modelo_chat, PROMPT_RIESGO, pedido, 100)))
        if rapido == ("sin_riesgo", "ninguno"):
            return Clasificacion("sin_riesgo", "ninguno", self.modelo_chat)

        # Posible riesgo (o respuesta inválida): lo confirma el modelo más preciso
        preciso = _validar(_extraer_json(self._llamar(self.modelo_riesgo, PROMPT_RIESGO, pedido, 100)))
        if preciso:
            return Clasificacion(*preciso, self.modelo_riesgo)
        if rapido:
            return Clasificacion(*rapido, self.modelo_chat)
        return None

    def responder(self, system: str, historial: list[dict]) -> str:
        return self._llamar(self.modelo_chat, system, historial, 400)


_cliente: ClienteIA | None = None


def get_cliente_ia() -> ClienteIA | None:
    """Dependencia de FastAPI. Devuelve None si no hay clave de API configurada."""
    global _cliente
    clave = get_settings().anthropic_api_key
    if not clave:
        return None
    if _cliente is None:
        _cliente = ClienteIA(clave)
    return _cliente
