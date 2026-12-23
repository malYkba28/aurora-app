"""Eventos de temporada (etapa 3). Se repiten cada año en las mismas fechas, en hora de Nayarit.

Durante un evento se puede comprar con Soles su accesorio exclusivo; quien lo compra se lo queda.
No dan Soles extra ni premios al azar: no se busca que la gente juegue más (RF19).
PENDIENTE: el psicólogo del equipo revisa los mensajes (sobre todo el de Día de Muertos).
"""

from datetime import date, datetime
from zoneinfo import ZoneInfo

from .config import get_settings

# código: (nombre, (mes, día) inicio, (mes, día) fin, mensaje, accesorio, nombre del accesorio, lugar, precio)
EVENTOS = {
    "fin_de_ano": ("Fiestas de fin de año", (12, 12), (1, 6),
                   "Las fiestas pueden ser alegres o pesadas. Si sientes soledad, aquí estamos contigo.",
                   "gorro_festivo", "Gorro festivo", "cabeza", 40),
    "amor_amistad": ("Día del Amor y la Amistad", (2, 10), (2, 16),
                     "El cariño también es para ti: date un momento para cuidarte.",
                     "corazon", "Corazón", "cuello", 30),
    "primavera": ("Llegó la primavera", (3, 20), (4, 2),
                  "Como las flores, cada quien crece a su ritmo.",
                  "corona_mariposas", "Corona de mariposas", "cabeza", 40),
    "salud_mental": ("Día Mundial de la Salud Mental", (10, 6), (10, 12),
                     "Pedir ayuda es un acto de valentía. Tu bienestar importa.",
                     "liston_salud_mental", "Listón de la salud mental", "cuello", 10),
    "dia_de_muertos": ("Día de Muertos", (10, 28), (11, 3),
                       "Recordamos con cariño a quienes queremos. Si extrañas a alguien, puedes platicarlo con Rayito.",
                       "flor_cempasuchil", "Flor de cempasúchil", "cabeza", 40),
}


def hoy_local() -> date:
    return datetime.now(ZoneInfo(get_settings().zona_horaria)).date()


def _dentro(hoy: date, inicio: tuple[int, int], fin: tuple[int, int]) -> bool:
    d = (hoy.month, hoy.day)
    return inicio <= d <= fin if inicio <= fin else (d >= inicio or d <= fin)  # p. ej. del 12 dic al 6 ene


def evento_activo(hoy: date) -> str | None:
    return next((c for c, e in EVENTOS.items() if _dentro(hoy, e[1], e[2])), None)


def fin_del_evento(codigo: str, hoy: date) -> date:
    _, inicio, fin, *_ = EVENTOS[codigo]
    anio = hoy.year + 1 if inicio > fin and (hoy.month, hoy.day) >= inicio else hoy.year
    return date(anio, *fin)


def cosmetico_de_evento(cosmetico: str) -> str | None:
    return next((c for c, e in EVENTOS.items() if e[4] == cosmetico), None)
