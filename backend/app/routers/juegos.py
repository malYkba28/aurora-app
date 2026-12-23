"""Etapa 3: minijuegos, Soles, logros, accesorios del avatar y frasco de gratitud (RF18, RF19, RF45, RF46).

Los catálogos viven aquí. Los logros se revisan a partir de lo que el usuario ya hizo, así no hay que
tocar cada ruta: se actualizan al consultar Juegos, Logros o la tienda, y al terminar una partida.
"""

import math
from datetime import date, datetime

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from .. import eventos
from ..cifrado import cifrar, descifrar
from ..eventos import EVENTOS, cosmetico_de_evento, evento_activo, fin_del_evento
from ..db import get_db
from ..models import (
    Avatar,
    Cita,
    ContactoConfianza,
    Gratitud,
    Inventario,
    LogroUsuario,
    MovimientoSoles,
    Partida,
    RegistroAnimo,
    UsoDiario,
    Usuario,
)
from ..security import ahora_utc
from .auth import usuario_actual

router = APIRouter(tags=["Juegos y Soles"])

LIMITE_MINUTOS_JUEGO = 30  # RF46: el globo de respiración no cuenta
SOLES_POR_MINUTO = 1
MAX_SOLES_PARTIDA = 10
MAX_SOLES_JUEGO_DIA = 50

JUEGOS = {
    "respiracion": "Globo de respiración",
    "jardin": "Jardín que crece",
    "mandalas": "Mandalas para colorear",
    "memorama": "Memorama de emociones",
    "burbujas": "Burbujas para reventar",
    "gratitud": "Frasco de gratitud",
    "rompecabezas": "Rompecabezas tranquilos",
}
SIN_LIMITE = {"respiracion"}  # ejercicios de relajación (RF43, RF46)

# Accesorios 2D del avatar (el 3D llega con los modelos de Kevin). slot: dónde se ponen.
COSMETICOS = {
    "gorro_lana": {"nombre": "Gorro de lana", "slot": "cabeza", "precio": 30},
    "corona_flores": {"nombre": "Corona de flores", "slot": "cabeza", "precio": 60},
    "sombrero_sol": {"nombre": "Sombrero de sol", "slot": "cabeza", "precio": 45},
    "lentes_redondos": {"nombre": "Lentes redondos", "slot": "cara", "precio": 25},
    "lentes_estrella": {"nombre": "Lentes de estrella", "slot": "cara", "precio": 50},
    "bufanda": {"nombre": "Bufanda", "slot": "cuello", "precio": 35},
    "audifonos": {"nombre": "Audífonos", "slot": "cabeza", "precio": 70},
    "mono": {"nombre": "Moño", "slot": "cuello", "precio": 20},
    "halo_rayito": {"nombre": "Halo de Rayito", "slot": "cabeza", "precio": None},  # solo por logro
}
# Accesorios de los eventos de temporada: solo se compran mientras dura su evento.
COSMETICOS.update({e[4]: {"nombre": e[5], "slot": e[6], "precio": e[7]} for e in EVENTOS.values()})

# Logros: (nombre, descripción, Soles de premio, accesorio de premio)
LOGROS = {
    "primer_animo": ("Primer paso", "Registraste tu ánimo por primera vez", 5, None),
    "animo_7_dias": ("Una semana contigo", "Registraste tu ánimo 7 días distintos", 20, None),
    "animo_30_dias": ("Constancia", "Registraste tu ánimo 30 días distintos", 50, "halo_rayito"),
    "primera_respiracion": ("Respira", "Hiciste tu primer ejercicio de respiración", 5, None),
    "respiracion_10": ("Calma", "Hiciste 10 ejercicios de respiración", 20, None),
    "primera_partida": ("A jugar", "Jugaste tu primer minijuego", 5, None),
    "todos_los_juegos": ("Explorador", "Probaste todos los minijuegos", 30, None),
    "gratitud_10": ("Frasco lleno", "Guardaste 10 cosas por las que agradeces", 20, None),
    "red_de_apoyo": ("Red de apoyo", "Agregaste un contacto de confianza", 10, None),
    "primera_cita": ("Pedir ayuda es valiente", "Tuviste tu primera cita con un psicólogo", 30, None),
}


def saldo(db: Session, usuario_id: int) -> int:
    return int(db.scalar(select(func.coalesce(func.sum(MovimientoSoles.cantidad), 0))
                         .where(MovimientoSoles.usuario_id == usuario_id)))


def _mover(db: Session, usuario_id: int, cantidad: int, motivo: str, referencia: str | None = None) -> None:
    if cantidad:
        db.add(MovimientoSoles(usuario_id=usuario_id, cantidad=cantidad, motivo=motivo, referencia=referencia,
                               creado_en=ahora_utc()))


def _cumple(db: Session, uid: int, codigo: str) -> bool:
    def cuenta(q) -> int:
        return int(db.scalar(q) or 0)

    dias_animo = lambda: cuenta(select(func.count(func.distinct(func.date(RegistroAnimo.creado_en))))  # noqa: E731
                                .where(RegistroAnimo.usuario_id == uid))
    partidas = lambda juego=None: cuenta(select(func.count(Partida.id)).where(  # noqa: E731
        Partida.usuario_id == uid, *([Partida.juego == juego] if juego else [])))
    return {
        "primer_animo": lambda: dias_animo() >= 1,
        "animo_7_dias": lambda: dias_animo() >= 7,
        "animo_30_dias": lambda: dias_animo() >= 30,
        "primera_respiracion": lambda: partidas("respiracion") >= 1,
        "respiracion_10": lambda: partidas("respiracion") >= 10,
        "primera_partida": lambda: cuenta(select(func.count(Partida.id)).where(
            Partida.usuario_id == uid, Partida.juego != "respiracion")) >= 1,
        "todos_los_juegos": lambda: cuenta(select(func.count(func.distinct(Partida.juego))).where(
            Partida.usuario_id == uid)) >= len(JUEGOS),
        "gratitud_10": lambda: cuenta(select(func.count(Gratitud.id)).where(Gratitud.usuario_id == uid)) >= 10,
        "red_de_apoyo": lambda: cuenta(select(func.count(ContactoConfianza.id)).where(
            ContactoConfianza.usuario_id == uid)) >= 1,
        "primera_cita": lambda: cuenta(select(func.count(Cita.id)).where(
            Cita.usuario_id == uid, Cita.estado == "completada")) >= 1,
    }[codigo]()


def actualizar_logros(db: Session, usuario: Usuario) -> list[str]:
    """Da los logros nuevos (con sus Soles y accesorios). Devuelve los códigos recién obtenidos."""
    ya = set(db.scalars(select(LogroUsuario.codigo).where(LogroUsuario.usuario_id == usuario.id)).all())
    nuevos = []
    for codigo, (_, _, premio, cosmetico) in LOGROS.items():
        if codigo in ya or not _cumple(db, usuario.id, codigo):
            continue
        db.add(LogroUsuario(usuario_id=usuario.id, codigo=codigo, obtenido_en=ahora_utc()))
        _mover(db, usuario.id, premio, "logro", codigo)
        if cosmetico and not _tiene(db, usuario.id, cosmetico):
            db.add(Inventario(usuario_id=usuario.id, cosmetico=cosmetico, como="logro", obtenido_en=ahora_utc()))
        nuevos.append(codigo)
    if nuevos:
        db.commit()
    return nuevos


def _tiene(db: Session, uid: int, cosmetico: str) -> bool:
    return db.scalars(select(Inventario).where(Inventario.usuario_id == uid,
                                               Inventario.cosmetico == cosmetico)).first() is not None


def _uso_hoy(db: Session, uid: int) -> UsoDiario:
    hoy = date.today()
    uso = db.get(UsoDiario, (uid, hoy))
    if uso is None:
        uso = UsoDiario(usuario_id=uid, fecha=hoy, mensajes_enviados=0, minutos_juego=0)
        db.add(uso)
        db.flush()
    return uso


def _soles_juego_hoy(db: Session, uid: int) -> int:
    inicio = datetime.combine(date.today(), datetime.min.time())
    return int(db.scalar(select(func.coalesce(func.sum(Partida.soles_ganados), 0)).where(
        Partida.usuario_id == uid, Partida.creado_en >= inicio)))


# ---------- Estado de Juegos ----------

class LogroOut(BaseModel):
    codigo: str
    nombre: str
    descripcion: str
    premio_soles: int
    premio_cosmetico: str | None
    obtenido: bool
    obtenido_en: datetime | None


class EstadoJuegos(BaseModel):
    soles: int
    minutos_usados: int
    minutos_restantes: int
    limite_minutos: int
    juegos: dict[str, str]
    nivel_jardin: int = Field(description="0 a 10: crece con el ánimo registrado y la respiración")
    logros_nuevos: list[LogroOut]


def _logros(db: Session, uid: int) -> list[LogroOut]:
    ob = {l.codigo: l.obtenido_en for l in db.scalars(select(LogroUsuario).where(LogroUsuario.usuario_id == uid))}
    return [LogroOut(codigo=c, nombre=n, descripcion=d, premio_soles=s, premio_cosmetico=cos, obtenido=c in ob,
                     obtenido_en=ob.get(c)) for c, (n, d, s, cos) in LOGROS.items()]


def _nivel_jardin(db: Session, uid: int) -> int:
    """El jardín crece con cada día que registras tu ánimo y cada ejercicio de respiración (RF18 #2)."""
    dias = int(db.scalar(select(func.count(func.distinct(func.date(RegistroAnimo.creado_en))))
                         .where(RegistroAnimo.usuario_id == uid)) or 0)
    resp = int(db.scalar(select(func.count(Partida.id)).where(Partida.usuario_id == uid,
                                                               Partida.juego == "respiracion")) or 0)
    return min(10, (dias + resp) // 3)


def _estado(db: Session, usuario: Usuario, nuevos: list[str]) -> EstadoJuegos:
    uso = db.get(UsoDiario, (usuario.id, date.today()))
    usados = uso.minutos_juego if uso else 0
    todos = {l.codigo: l for l in _logros(db, usuario.id)}
    return EstadoJuegos(soles=saldo(db, usuario.id), minutos_usados=usados,
                        minutos_restantes=max(0, LIMITE_MINUTOS_JUEGO - usados), limite_minutos=LIMITE_MINUTOS_JUEGO,
                        juegos=JUEGOS, nivel_jardin=_nivel_jardin(db, usuario.id),
                        logros_nuevos=[todos[c] for c in nuevos])


@router.get("/juegos/estado", response_model=EstadoJuegos)
def estado_juegos(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> EstadoJuegos:
    return _estado(db, usuario, actualizar_logros(db, usuario))


class PartidaIn(BaseModel):
    juego: str
    segundos: int = Field(ge=1, le=3600)


class PartidaOut(EstadoJuegos):
    soles_ganados: int
    mensaje: str


@router.post("/juegos/partidas", response_model=PartidaOut, status_code=status.HTTP_201_CREATED)
def terminar_partida(datos: PartidaIn, usuario: Usuario = Depends(usuario_actual),
                     db: Session = Depends(get_db)) -> PartidaOut:
    """La app la manda al salir de un juego. Suma minutos al límite diario (salvo respiración) y da Soles."""
    if datos.juego not in JUEGOS:
        raise HTTPException(422, "Juego desconocido")
    minutos = math.ceil(datos.segundos / 60)
    uso = _uso_hoy(db, usuario.id)
    if datos.juego not in SIN_LIMITE:
        disponibles = max(0, LIMITE_MINUTOS_JUEGO - uso.minutos_juego)
        if disponibles == 0:
            raise HTTPException(status.HTTP_409_CONFLICT,
                                "Ya jugaste tus 30 minutos de hoy. El globo de respiración sigue disponible.")
        minutos = min(minutos, disponibles)
        uso.minutos_juego += minutos
    soles = min(MAX_SOLES_PARTIDA, minutos * SOLES_POR_MINUTO,
                max(0, MAX_SOLES_JUEGO_DIA - _soles_juego_hoy(db, usuario.id)))
    db.add(Partida(usuario_id=usuario.id, juego=datos.juego, segundos=datos.segundos, soles_ganados=soles,
                   creado_en=ahora_utc()))
    _mover(db, usuario.id, soles, "juego", datos.juego)
    db.commit()
    nuevos = actualizar_logros(db, usuario)
    e = _estado(db, usuario, nuevos)
    mensaje = f"¡Ganaste {soles} Soles!" if soles else "¡Bien hecho! Hoy ya juntaste todos los Soles de juego."
    return PartidaOut(**e.model_dump(), soles_ganados=soles, mensaje=mensaje)


@router.get("/logros", response_model=list[LogroOut])
def logros(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[LogroOut]:
    actualizar_logros(db, usuario)
    return _logros(db, usuario.id)


class MovimientoOut(BaseModel):
    cantidad: int
    motivo: str
    referencia: str | None
    fecha: datetime


@router.get("/soles/movimientos", response_model=list[MovimientoOut])
def movimientos(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[MovimientoOut]:
    filas = db.scalars(select(MovimientoSoles).where(MovimientoSoles.usuario_id == usuario.id)
                       .order_by(MovimientoSoles.id.desc()).limit(50)).all()
    return [MovimientoOut(cantidad=m.cantidad, motivo=m.motivo, referencia=m.referencia, fecha=m.creado_en)
            for m in filas]


# ---------- Tienda de accesorios (RF19) ----------

class CosmeticoOut(BaseModel):
    codigo: str
    nombre: str
    slot: str
    precio_soles: int | None
    tengo: bool
    equipado: bool
    evento: str | None = None  # nombre del evento si es de temporada
    disponible_hasta: date | None = None


class EventoOut(BaseModel):
    codigo: str
    nombre: str
    mensaje: str
    termina: date
    accesorio: str
    accesorio_nombre: str


class TiendaOut(BaseModel):
    soles: int
    cosmeticos: list[CosmeticoOut]
    evento: EventoOut | None = None


def _evento_out(hoy: date) -> EventoOut | None:
    c = evento_activo(hoy)
    if c is None:
        return None
    nombre, _, _, mensaje, acc, acc_nombre, _, _ = EVENTOS[c]
    return EventoOut(codigo=c, nombre=nombre, mensaje=mensaje, termina=fin_del_evento(c, hoy), accesorio=acc,
                     accesorio_nombre=acc_nombre)


def _equipados(db: Session, uid: int) -> list[str]:
    a = db.get(Avatar, uid)
    return list((a.configuracion or {}).get("cosmeticos", [])) if a else []


def _tienda(db: Session, uid: int) -> TiendaOut:
    tengo = set(db.scalars(select(Inventario.cosmetico).where(Inventario.usuario_id == uid)).all())
    eq = set(_equipados(db, uid))
    hoy = eventos.hoy_local()
    activo = evento_activo(hoy)
    lista = []
    for c, d in COSMETICOS.items():
        ev = cosmetico_de_evento(c)
        if ev is not None and ev != activo and c not in tengo:
            continue  # los de temporada solo se ven durante su evento, o si ya los tienes
        lista.append(CosmeticoOut(
            codigo=c, nombre=d["nombre"], slot=d["slot"], precio_soles=d["precio"], tengo=c in tengo,
            equipado=c in eq, evento=EVENTOS[ev][0] if ev else None,
            disponible_hasta=fin_del_evento(ev, hoy) if ev is not None and ev == activo else None))
    lista.sort(key=lambda c: c.disponible_hasta is None)  # primero el del evento actual
    return TiendaOut(soles=saldo(db, uid), cosmeticos=lista, evento=_evento_out(hoy))


@router.get("/tienda", response_model=TiendaOut)
def tienda(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> TiendaOut:
    actualizar_logros(db, usuario)
    return _tienda(db, usuario.id)


@router.post("/tienda/{codigo}/comprar", response_model=TiendaOut)
def comprar(codigo: str, usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> TiendaOut:
    """Solo con Soles (sin cajas de premios al azar, RF19). Los pagos con dinero real llegan en la etapa 4."""
    c = COSMETICOS.get(codigo)
    if c is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Accesorio no encontrado")
    if c["precio"] is None:
        raise HTTPException(status.HTTP_409_CONFLICT, "Este accesorio se gana con un logro")
    ev = cosmetico_de_evento(codigo)
    if ev is not None and ev != evento_activo(eventos.hoy_local()):
        raise HTTPException(status.HTTP_409_CONFLICT, "Este accesorio solo está disponible durante su evento")
    if _tiene(db, usuario.id, codigo):
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya tienes este accesorio")
    if saldo(db, usuario.id) < c["precio"]:
        raise HTTPException(status.HTTP_409_CONFLICT, "Te faltan Soles. Juega o registra tu ánimo para ganar más.")
    _mover(db, usuario.id, -c["precio"], "compra", codigo)
    db.add(Inventario(usuario_id=usuario.id, cosmetico=codigo, como="soles", obtenido_en=ahora_utc()))
    db.commit()
    return _tienda(db, usuario.id)


class EquiparIn(BaseModel):
    cosmeticos: list[str] = Field(max_length=3)


@router.put("/tienda/equipar", response_model=TiendaOut)
def equipar(datos: EquiparIn, usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> TiendaOut:
    """Uno por lugar: cabeza, cara y cuello. Se guarda en la configuración del avatar."""
    slots = set()
    for c in datos.cosmeticos:
        if c not in COSMETICOS or not _tiene(db, usuario.id, c):
            raise HTTPException(status.HTTP_409_CONFLICT, "No tienes ese accesorio")
        if COSMETICOS[c]["slot"] in slots:
            raise HTTPException(422, "Solo un accesorio por lugar (cabeza, cara o cuello)")
        slots.add(COSMETICOS[c]["slot"])
    a = db.get(Avatar, usuario.id)
    if a is None:
        raise HTTPException(status.HTTP_409_CONFLICT, "Primero crea tu avatar")
    a.configuracion = {**(a.configuracion or {}), "cosmeticos": list(dict.fromkeys(datos.cosmeticos))}
    db.commit()
    return _tienda(db, usuario.id)



@router.get("/eventos/actual", response_model=EventoOut | None)
def evento_actual(usuario: Usuario = Depends(usuario_actual)) -> EventoOut | None:
    return _evento_out(eventos.hoy_local())


# ---------- Frasco de gratitud (RF18 #6) ----------

class GratitudIn(BaseModel):
    texto: str = Field(min_length=1, max_length=300)


class GratitudOut(BaseModel):
    id: int
    texto: str
    fecha: datetime


@router.get("/gratitud", response_model=list[GratitudOut])
def ver_gratitud(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[GratitudOut]:
    filas = db.scalars(select(Gratitud).where(Gratitud.usuario_id == usuario.id)
                       .order_by(Gratitud.id.desc()).limit(200)).all()
    return [GratitudOut(id=g.id, texto=descifrar(g.texto), fecha=g.creado_en) for g in filas]


@router.post("/gratitud", response_model=GratitudOut, status_code=status.HTTP_201_CREATED)
def agregar_gratitud(datos: GratitudIn, usuario: Usuario = Depends(usuario_actual),
                     db: Session = Depends(get_db)) -> GratitudOut:
    texto = " ".join(datos.texto.split())
    if not texto:
        raise HTTPException(422, "Escribe algo por lo que agradeces")
    g = Gratitud(usuario_id=usuario.id, texto=cifrar(texto), creado_en=ahora_utc())
    db.add(g)
    db.commit()
    actualizar_logros(db, usuario)
    return GratitudOut(id=g.id, texto=texto, fecha=g.creado_en)


@router.delete("/gratitud/{gratitud_id}", status_code=status.HTTP_204_NO_CONTENT)
def borrar_gratitud(gratitud_id: int, usuario: Usuario = Depends(usuario_actual),
                    db: Session = Depends(get_db)) -> Response:
    g = db.get(Gratitud, gratitud_id)
    if g is None or g.usuario_id != usuario.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No encontrado")
    db.delete(g)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
