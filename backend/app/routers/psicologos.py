"""Psicólogos: solicitud, perfil, disponibilidad, directorio y horarios libres (RF03, RF11, RF13, RF50)."""

from datetime import date, datetime, time, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from pydantic import BaseModel, Field, field_validator, model_validator
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ..agenda import a_local, horarios_libres
from ..config import get_settings
from ..db import get_db
from ..models import Calificacion, Cita, DiaBloqueado, Disponibilidad, Psicologo, RelacionPaciente, Usuario
from ..security import ahora_utc
from .auth import calcular_edad, usuario_actual

router = APIRouter(prefix="/psicologos", tags=["Psicólogos"])

ESPECIALIDADES = (
    "Psicología clínica", "Psicología infantil y adolescente", "Terapia de pareja y familia",
    "Ansiedad y depresión", "Adicciones", "Duelo", "Psicología educativa", "Otra",
)


def zona() -> ZoneInfo:
    return ZoneInfo(get_settings().zona_horaria)


def psicologo_actual(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> Psicologo:
    """El perfil profesional del usuario (cualquier estado)."""
    p = db.scalars(select(Psicologo).where(Psicologo.usuario_id == usuario.id)).first()
    if p is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No tienes perfil de psicólogo")
    return p


def psicologo_aprobado(p: Psicologo = Depends(psicologo_actual)) -> Psicologo:
    if p.estado != "aprobado":
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Tu perfil de psicólogo todavía no está aprobado")
    return p


# ---------- Perfil propio ----------

class PerfilIn(BaseModel):
    cedula: str = Field(pattern=r"^[0-9]{7,8}$", description="Cédula profesional (7 u 8 dígitos)")
    especialidad: str
    descripcion: str | None = Field(default=None, max_length=2000)
    precio_mxn: Decimal = Field(ge=0, le=10000, decimal_places=2)
    modalidad: str = Field(pattern="^(presencial|videollamada|ambas)$")
    direccion_consultorio: str | None = Field(default=None, max_length=255)
    municipio: str | None = Field(default=None, max_length=80)
    duracion_cita_min: int = Field(default=50, ge=20, le=120)

    @field_validator("especialidad")
    @classmethod
    def especialidad_valida(cls, v: str) -> str:
        if v not in ESPECIALIDADES:
            raise ValueError("Especialidad no válida")
        return v

    @model_validator(mode="after")
    def direccion_si_presencial(self):
        if self.modalidad in ("presencial", "ambas") and not (self.direccion_consultorio or "").strip():
            raise ValueError("Para citas presenciales escribe la dirección del consultorio")
        return self


class PerfilOut(BaseModel):
    id: int
    nombre: str
    cedula: str
    especialidad: str
    descripcion: str | None
    precio_mxn: float
    modalidad: str
    direccion_consultorio: str | None
    municipio: str | None
    duracion_cita_min: int
    estado: str
    motivo_rechazo: str | None


def perfil_out(p: Psicologo, u: Usuario) -> PerfilOut:
    return PerfilOut(id=p.id, nombre=u.nombre, cedula=p.cedula, especialidad=p.especialidad, descripcion=p.descripcion,
                     precio_mxn=float(p.precio_mxn), modalidad=p.modalidad,
                     direccion_consultorio=p.direccion_consultorio, municipio=p.municipio,
                     duracion_cita_min=p.duracion_cita_min, estado=p.estado, motivo_rechazo=p.motivo_rechazo)


def _aplicar(p: Psicologo, d: PerfilIn) -> None:
    for campo in ("cedula", "especialidad", "precio_mxn", "modalidad", "municipio", "duracion_cita_min"):
        setattr(p, campo, getattr(d, campo))
    p.descripcion = (d.descripcion or "").strip() or None
    if d.modalidad == "videollamada":
        p.direccion_consultorio = None
    else:
        p.direccion_consultorio = (d.direccion_consultorio or "").strip() or None


@router.get("/especialidades", response_model=list[str])
def especialidades() -> list[str]:
    return list(ESPECIALIDADES)


@router.post("/solicitud", response_model=PerfilOut, status_code=status.HTTP_201_CREATED)
def solicitar(datos: PerfilIn, usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> PerfilOut:
    """Un usuario pide ser psicólogo. Queda pendiente hasta que el administrador revise la cédula (RF03, RF40)."""
    if calcular_edad(usuario.fecha_nacimiento) < get_settings().edad_mayoria:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Debes ser mayor de edad")
    if db.scalars(select(Psicologo).where(Psicologo.usuario_id == usuario.id)).first():
        raise HTTPException(status.HTTP_409_CONFLICT, "Ya enviaste tu solicitud")
    if db.scalars(select(Psicologo).where(Psicologo.cedula == datos.cedula)).first():
        raise HTTPException(status.HTTP_409_CONFLICT, "Esa cédula ya está registrada")
    p = Psicologo(usuario_id=usuario.id, estado="pendiente", creado_en=ahora_utc())
    _aplicar(p, datos)
    db.add(p)
    db.commit()
    return perfil_out(p, usuario)


@router.get("/yo", response_model=PerfilOut)
def mi_perfil(p: Psicologo = Depends(psicologo_actual), usuario: Usuario = Depends(usuario_actual)) -> PerfilOut:
    return perfil_out(p, usuario)


@router.put("/yo", response_model=PerfilOut)
def editar_perfil(datos: PerfilIn, p: Psicologo = Depends(psicologo_actual),
                  usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> PerfilOut:
    if datos.cedula != p.cedula:
        if p.estado == "aprobado":
            raise HTTPException(status.HTTP_409_CONFLICT, "Para cambiar tu cédula escribe a soporte")
        if db.scalars(select(Psicologo).where(Psicologo.cedula == datos.cedula, Psicologo.id != p.id)).first():
            raise HTTPException(status.HTTP_409_CONFLICT, "Esa cédula ya está registrada")
    _aplicar(p, datos)
    if p.estado == "rechazado":  # corrigió los datos: vuelve a revisión
        p.estado, p.motivo_rechazo = "pendiente", None
    db.commit()
    return perfil_out(p, usuario)


# ---------- Disponibilidad y días bloqueados (RF13) ----------

class BloqueIn(BaseModel):
    dia_semana: int = Field(ge=0, le=6, description="0 = lunes … 6 = domingo")
    hora_inicio: time
    hora_fin: time

    @model_validator(mode="after")
    def orden(self):
        if self.hora_fin <= self.hora_inicio:
            raise ValueError("La hora de fin debe ser después de la de inicio")
        return self


@router.get("/yo/disponibilidad", response_model=list[BloqueIn])
def ver_disponibilidad(p: Psicologo = Depends(psicologo_actual), db: Session = Depends(get_db)) -> list[BloqueIn]:
    filas = db.scalars(select(Disponibilidad).where(Disponibilidad.psicologo_id == p.id)
                       .order_by(Disponibilidad.dia_semana, Disponibilidad.hora_inicio)).all()
    return [BloqueIn(dia_semana=f.dia_semana, hora_inicio=f.hora_inicio, hora_fin=f.hora_fin) for f in filas]


@router.put("/yo/disponibilidad", response_model=list[BloqueIn])
def guardar_disponibilidad(bloques: list[BloqueIn], p: Psicologo = Depends(psicologo_actual),
                           db: Session = Depends(get_db)) -> list[BloqueIn]:
    """Reemplaza todo el horario semanal. Las citas ya agendadas no se tocan."""
    if len(bloques) > 42:
        raise HTTPException(422, "Demasiados bloques de horario")
    for i, a in enumerate(bloques):
        for b in bloques[i + 1:]:
            if a.dia_semana == b.dia_semana and a.hora_inicio < b.hora_fin and b.hora_inicio < a.hora_fin:
                raise HTTPException(422, "Hay bloques de horario que se enciman")
    db.query(Disponibilidad).filter(Disponibilidad.psicologo_id == p.id).delete()
    for b in bloques:
        db.add(Disponibilidad(psicologo_id=p.id, dia_semana=b.dia_semana, hora_inicio=b.hora_inicio, hora_fin=b.hora_fin))
    db.commit()
    return sorted(bloques, key=lambda b: (b.dia_semana, b.hora_inicio))


class BloqueoIn(BaseModel):
    fecha_inicio: date
    fecha_fin: date
    motivo: str | None = Field(default=None, max_length=120)

    @model_validator(mode="after")
    def orden(self):
        if self.fecha_fin < self.fecha_inicio:
            raise ValueError("La fecha de fin no puede ser antes de la de inicio")
        return self


class BloqueoOut(BloqueoIn):
    id: int


@router.get("/yo/bloqueos", response_model=list[BloqueoOut])
def ver_bloqueos(p: Psicologo = Depends(psicologo_actual), db: Session = Depends(get_db)) -> list[BloqueoOut]:
    filas = db.scalars(select(DiaBloqueado).where(DiaBloqueado.psicologo_id == p.id)
                       .order_by(DiaBloqueado.fecha_inicio)).all()
    return [BloqueoOut(id=f.id, fecha_inicio=f.fecha_inicio, fecha_fin=f.fecha_fin, motivo=f.motivo) for f in filas]


@router.post("/yo/bloqueos", response_model=BloqueoOut, status_code=status.HTTP_201_CREATED)
def bloquear(datos: BloqueoIn, p: Psicologo = Depends(psicologo_actual), db: Session = Depends(get_db)) -> BloqueoOut:
    """Bloquear días no cancela citas ya agendadas: el psicólogo debe cancelarlas aparte (RF30)."""
    b = DiaBloqueado(psicologo_id=p.id, fecha_inicio=datos.fecha_inicio, fecha_fin=datos.fecha_fin,
                     motivo=(datos.motivo or "").strip() or None)
    db.add(b)
    db.commit()
    return BloqueoOut(id=b.id, fecha_inicio=b.fecha_inicio, fecha_fin=b.fecha_fin, motivo=b.motivo)


@router.delete("/yo/bloqueos/{bloqueo_id}", status_code=status.HTTP_204_NO_CONTENT)
def desbloquear(bloqueo_id: int, p: Psicologo = Depends(psicologo_actual), db: Session = Depends(get_db)) -> Response:
    b = db.get(DiaBloqueado, bloqueo_id)
    if b is None or b.psicologo_id != p.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Bloqueo no encontrado")
    db.delete(b)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ---------- Directorio público (RF11, RF27) ----------

class TarjetaPsicologo(BaseModel):
    id: int
    nombre: str
    especialidad: str
    descripcion: str | None
    precio_mxn: float
    modalidad: str
    municipio: str | None
    direccion_consultorio: str | None
    duracion_cita_min: int
    calificacion: float | None
    num_calificaciones: int


def _calificaciones(db: Session, ids: list[int]) -> dict[int, tuple[float, int]]:
    if not ids:
        return {}
    filas = db.execute(
        select(Cita.psicologo_id, func.avg(Calificacion.estrellas), func.count(Calificacion.id))
        .join(Calificacion, Calificacion.cita_id == Cita.id)
        .where(Cita.psicologo_id.in_(ids)).group_by(Cita.psicologo_id)
    ).all()
    return {pid: (round(float(prom), 1), n) for pid, prom, n in filas}


def _tarjeta(p: Psicologo, u: Usuario, cal: dict) -> TarjetaPsicologo:
    prom, n = cal.get(p.id, (None, 0))
    return TarjetaPsicologo(id=p.id, nombre=u.nombre, especialidad=p.especialidad, descripcion=p.descripcion,
                            precio_mxn=float(p.precio_mxn), modalidad=p.modalidad, municipio=p.municipio,
                            direccion_consultorio=p.direccion_consultorio, duracion_cita_min=p.duracion_cita_min,
                            calificacion=prom, num_calificaciones=n)


@router.get("", response_model=list[TarjetaPsicologo])
def directorio(
    especialidad: str | None = None,
    modalidad: str | None = Query(default=None, pattern="^(presencial|videollamada)$"),
    precio_max: float | None = Query(default=None, ge=0),
    municipio: str | None = None,
    orden: str = Query(default="calificacion", pattern="^(calificacion|precio)$"),
    usuario: Usuario = Depends(usuario_actual),
    db: Session = Depends(get_db),
) -> list[TarjetaPsicologo]:
    q = select(Psicologo, Usuario).join(Usuario, Usuario.id == Psicologo.usuario_id).where(
        Psicologo.estado == "aprobado", Usuario.estado == "activo", Psicologo.usuario_id != usuario.id)
    if especialidad:
        q = q.where(Psicologo.especialidad == especialidad)
    if modalidad:
        q = q.where(Psicologo.modalidad.in_((modalidad, "ambas")))
    if precio_max is not None:
        q = q.where(Psicologo.precio_mxn <= precio_max)
    if municipio:
        q = q.where(Psicologo.municipio == municipio)
    filas = db.execute(q).all()
    cal = _calificaciones(db, [p.id for p, _ in filas])
    tarjetas = [_tarjeta(p, u, cal) for p, u in filas]
    if orden == "precio":
        tarjetas.sort(key=lambda t: (t.precio_mxn, t.nombre))
    else:
        tarjetas.sort(key=lambda t: (-(t.calificacion or 0), -t.num_calificaciones, t.nombre))
    return tarjetas


@router.get("/{psicologo_id}/sugerencias", response_model=list[TarjetaPsicologo])
def sugerencias(psicologo_id: int, usuario: Usuario = Depends(usuario_actual),
                db: Session = Depends(get_db)) -> list[TarjetaPsicologo]:
    """RF49: otros psicólogos para quien fue rechazado. Primero los de la misma especialidad,
    sin incluir a ninguno que ya lo haya rechazado. Máximo 3."""
    p = db.get(Psicologo, psicologo_id)
    if p is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Psicólogo no encontrado")
    rechazaron = set(db.scalars(select(RelacionPaciente.psicologo_id).where(
        RelacionPaciente.usuario_id == usuario.id, RelacionPaciente.estado == "rechazada")).all())
    todos = directorio(usuario=usuario, db=db, especialidad=None, modalidad=None, precio_max=None, municipio=None,
                       orden="calificacion")
    otros = [t for t in todos if t.id != psicologo_id and t.id not in rechazaron]
    otros.sort(key=lambda t: t.especialidad != p.especialidad)  # estable: conserva el orden por calificación
    return otros[:3]


class Resena(BaseModel):
    estrellas: int
    comentario: str | None
    fecha: datetime


class PerfilPublico(TarjetaPsicologo):
    horario_semanal: list[BloqueIn]
    resenas: list[Resena]


def _aprobado_o_404(db: Session, psicologo_id: int) -> tuple[Psicologo, Usuario]:
    p = db.get(Psicologo, psicologo_id)
    u = db.get(Usuario, p.usuario_id) if p else None
    if p is None or p.estado != "aprobado" or u is None or u.estado != "activo":
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Psicólogo no encontrado")
    return p, u


@router.get("/{psicologo_id}", response_model=PerfilPublico)
def perfil_publico(psicologo_id: int, usuario: Usuario = Depends(usuario_actual),
                   db: Session = Depends(get_db)) -> PerfilPublico:
    p, u = _aprobado_o_404(db, psicologo_id)
    t = _tarjeta(p, u, _calificaciones(db, [p.id]))
    bloques = db.scalars(select(Disponibilidad).where(Disponibilidad.psicologo_id == p.id)
                         .order_by(Disponibilidad.dia_semana, Disponibilidad.hora_inicio)).all()
    resenas = db.execute(
        select(Calificacion).join(Cita, Cita.id == Calificacion.cita_id).where(Cita.psicologo_id == p.id)
        .order_by(Calificacion.creado_en.desc()).limit(20)).scalars().all()
    return PerfilPublico(
        **t.model_dump(),
        horario_semanal=[BloqueIn(dia_semana=b.dia_semana, hora_inicio=b.hora_inicio, hora_fin=b.hora_fin)
                         for b in bloques],
        resenas=[Resena(estrellas=r.estrellas, comentario=r.comentario, fecha=r.creado_en) for r in resenas],
    )


class HorarioLibre(BaseModel):
    inicio: datetime = Field(description="UTC")
    inicio_local: datetime = Field(description="Hora de Nayarit, para mostrar")


def calcular_libres(db: Session, p: Psicologo, desde: date, dias: int,
                    excluir_cita_id: int | None = None) -> list[datetime]:
    s = get_settings()
    bloques = [(b.dia_semana, b.hora_inicio, b.hora_fin) for b in
               db.scalars(select(Disponibilidad).where(Disponibilidad.psicologo_id == p.id)).all()]
    hasta = desde + timedelta(days=dias)
    bloqueos = [(b.fecha_inicio, b.fecha_fin) for b in db.scalars(
        select(DiaBloqueado).where(DiaBloqueado.psicologo_id == p.id, DiaBloqueado.fecha_fin >= desde,
                                   DiaBloqueado.fecha_inicio <= hasta)).all()]
    ocupadas = [(c.inicio, c.fin) for c in db.scalars(
        select(Cita).where(Cita.psicologo_id == p.id, Cita.estado == "agendada",
                           Cita.inicio >= datetime.combine(desde - timedelta(days=1), time()),
                           Cita.inicio <= datetime.combine(hasta + timedelta(days=1), time()))).all()
        if c.id != excluir_cita_id]
    return horarios_libres(desde=desde, dias=dias, bloques=bloques, bloqueos=bloqueos, ocupadas_utc=ocupadas,
                           duracion_min=p.duracion_cita_min, ahora_utc=ahora_utc(),
                           anticipacion=timedelta(hours=s.anticipacion_minima_horas), zona=zona())


@router.get("/{psicologo_id}/horarios", response_model=list[HorarioLibre])
def horarios(psicologo_id: int, desde: date | None = None, dias: int = Query(default=7, ge=1, le=31),
             usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> list[HorarioLibre]:
    p, _ = _aprobado_o_404(db, psicologo_id)
    z = zona()
    hoy = a_local(ahora_utc(), z).date()
    desde = max(desde or hoy, hoy)
    ultimo = hoy + timedelta(days=get_settings().dias_agenda)
    dias = max(0, min(dias, (ultimo - desde).days + 1))
    return [HorarioLibre(inicio=i, inicio_local=a_local(i, z)) for i in calcular_libres(db, p, desde, dias)]
