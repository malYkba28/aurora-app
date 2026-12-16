"""Cálculo de horarios libres de un psicólogo (RF13). Funciones puras para poder probarlas.

La disponibilidad semanal está en hora local (Nayarit); las citas se guardan en UTC.
"""

from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo


def a_utc(local: datetime, zona: ZoneInfo) -> datetime:
    """Hora local sin zona → UTC sin zona (como se guarda en MySQL)."""
    return local.replace(tzinfo=zona).astimezone(timezone.utc).replace(tzinfo=None)


def a_local(utc: datetime, zona: ZoneInfo) -> datetime:
    return utc.replace(tzinfo=timezone.utc).astimezone(zona).replace(tzinfo=None)


def se_enciman(a_ini: datetime, a_fin: datetime, b_ini: datetime, b_fin: datetime) -> bool:
    return a_ini < b_fin and b_ini < a_fin


def horarios_libres(
    *,
    desde: date,
    dias: int,
    bloques: list[tuple[int, time, time]],
    bloqueos: list[tuple[date, date]],
    ocupadas_utc: list[tuple[datetime, datetime]],
    duracion_min: int,
    ahora_utc: datetime,
    anticipacion: timedelta,
    zona: ZoneInfo,
) -> list[datetime]:
    """Inicios (UTC) de las citas que se pueden agendar.

    bloques: (dia_semana 0=lunes, hora_inicio, hora_fin) en hora local. Las citas van una tras otra
    desde la hora de inicio de cada bloque y deben terminar antes del fin del bloque.
    """
    dur = timedelta(minutes=duracion_min)
    libres: list[datetime] = []
    for d in range(dias):
        dia = desde + timedelta(days=d)
        if any(ini <= dia <= fin for ini, fin in bloqueos):
            continue
        for dia_semana, h_ini, h_fin in bloques:
            if dia_semana != dia.weekday():
                continue
            inicio = datetime.combine(dia, h_ini)
            limite = datetime.combine(dia, h_fin)
            while inicio + dur <= limite:
                ini_utc = a_utc(inicio, zona)
                fin_utc = ini_utc + dur
                if ini_utc >= ahora_utc + anticipacion and not any(
                    se_enciman(ini_utc, fin_utc, o_ini, o_fin) for o_ini, o_fin in ocupadas_utc
                ):
                    libres.append(ini_utc)
                inicio += dur
    return sorted(set(libres))
