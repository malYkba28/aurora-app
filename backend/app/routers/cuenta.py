"""Cuenta del usuario: estado del registro, términos, avatar, uso diario y borrar cuenta.

RF07 (avatar), RF26 (borrar cuenta), RF36 (términos), RF43/RF46 (límites diarios).
"""

import re
from datetime import date, datetime

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, Field, field_validator
from sqlalchemy import update
from sqlalchemy.orm import Session

from ..config import get_settings
from ..db import get_db
from ..cifrado import cifrar, descifrar
from ..models import Alerta, Avatar, BitacoraAcceso, Tutor, UsoDiario, Usuario
from ..security import ahora_utc, verificar_contrasena
from .auth import calcular_edad, usuario_actual
from .cuestionarios import cuestionario_inicial_completo

router = APIRouter(tags=["Cuenta"])

MAX_CONFIG_AVATAR = 4000  # caracteres del JSON de configuración


# ---------- Estado del registro (para saber qué pantalla mostrar) ----------

class EstadoCuenta(BaseModel):
    ine_verificada: bool
    es_menor: bool
    tutor_registrado: bool = Field(description="Solo cuenta para 16 y 17 años: datos y permiso del tutor")
    acepto_terminos: bool
    cuestionario_completado: bool
    avatar_creado: bool
    siguiente_paso: str = Field(description="verificar_ine | aceptar_terminos | cuestionario | crear_avatar | listo")


def _es_menor(u: Usuario) -> bool:
    return calcular_edad(u.fecha_nacimiento) < get_settings().edad_mayoria


def _tutor_listo(db: Session, u: Usuario) -> bool:
    t = db.query(Tutor).filter(Tutor.usuario_id == u.id).first()
    return t is not None and t.consentimiento_dado


def _pasos(db: Session, u: Usuario) -> dict:
    return {
        "es_menor": _es_menor(u),
        "tutor_registrado": _tutor_listo(db, u),
        "ine_verificada": u.ine_verificada,
        "requerir_ine": get_settings().requerir_ine,
        "acepto_terminos": u.acepto_terminos_en is not None and u.acepto_privacidad_en is not None,
        "cuestionario_completado": (cuestionario_inicial_completo(db, u.id)
                                    or not get_settings().requerir_cuestionario),
        "avatar_creado": db.get(Avatar, u.id) is not None,
    }


def siguiente_paso(p: dict) -> str:
    """Orden del flujo de la primera vez (documento de requisitos)."""
    if p.get("es_menor") and not p.get("tutor_registrado"):
        return "datos_tutor"  # 16 y 17 años: primero los datos y el permiso del tutor (RF02)
    if not p["ine_verificada"] and p.get("requerir_ine", True):
        return "verificar_ine"
    if not p["acepto_terminos"]:
        return "aceptar_terminos"
    if not p.get("cuestionario_completado", True):
        return "cuestionario"
    if not p["avatar_creado"]:
        return "crear_avatar"
    return "listo"


@router.get("/cuenta/estado", response_model=EstadoCuenta)
def estado(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> EstadoCuenta:
    p = _pasos(db, usuario)
    return EstadoCuenta(**{k: v for k, v in p.items() if k in EstadoCuenta.model_fields},
                        siguiente_paso=siguiente_paso(p))


# ---------- Tutor (16 y 17 años, RF02) ----------

_TELEFONO = r"^\+?[0-9]{10,15}$"


class TutorIn(BaseModel):
    nombre: str = Field(min_length=3, max_length=120)
    telefono: str
    consentimiento: bool = Field(description="El tutor dio su permiso para que el menor use Aurora")

    @field_validator("nombre")
    @classmethod
    def limpiar_nombre(cls, v: str) -> str:
        return " ".join(v.split())

    @field_validator("telefono")
    @classmethod
    def validar_telefono(cls, v: str) -> str:
        v = re.sub(r"[\s\-()]", "", v)
        if not re.match(_TELEFONO, v):
            raise ValueError("Teléfono inválido")
        return v


class TutorOut(BaseModel):
    nombre: str
    telefono: str | None
    consentimiento_dado: bool
    ine_verificada: bool


def _tutor_out(t: Tutor) -> TutorOut:
    return TutorOut(nombre=descifrar(t.nombre_tutor), telefono=descifrar(t.telefono_tutor),
                    consentimiento_dado=t.consentimiento_dado, ine_verificada=t.verificacion_ine_id is not None)


@router.get("/cuenta/tutor", response_model=TutorOut)
def ver_tutor(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> TutorOut:
    t = db.query(Tutor).filter(Tutor.usuario_id == usuario.id).first()
    if t is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Todavía no registras a tu tutor")
    return _tutor_out(t)


@router.put("/cuenta/tutor", response_model=TutorOut)
def guardar_tutor(datos: TutorIn, usuario: Usuario = Depends(usuario_actual),
                  db: Session = Depends(get_db)) -> TutorOut:
    """PENDIENTE: la verificación de la INE del tutor llega con el proveedor de INE."""
    if not _es_menor(usuario):
        raise HTTPException(status.HTTP_409_CONFLICT, "Solo las cuentas de 16 y 17 años registran tutor")
    if not datos.consentimiento:
        raise HTTPException(422, "Se necesita el permiso de tu madre, padre o tutor")
    t = db.query(Tutor).filter(Tutor.usuario_id == usuario.id).first()
    if t is None:
        t = Tutor(usuario_id=usuario.id, creado_en=ahora_utc())
        db.add(t)
    t.nombre_tutor = cifrar(datos.nombre)
    t.telefono_tutor = cifrar(datos.telefono)
    t.consentimiento_dado = True
    t.consentimiento_en = t.consentimiento_en or ahora_utc()
    db.commit()
    return _tutor_out(t)


# ---------- Términos y aviso de privacidad ----------

class AceptarIn(BaseModel):
    terminos: bool
    privacidad: bool


@router.post("/cuenta/aceptar-terminos", status_code=status.HTTP_204_NO_CONTENT)
def aceptar_terminos(datos: AceptarIn, usuario: Usuario = Depends(usuario_actual),
                     db: Session = Depends(get_db)) -> Response:
    if not (datos.terminos and datos.privacidad):
        raise HTTPException(422, "Para usar Aurora debes aceptar los términos y el aviso de privacidad")
    ahora = ahora_utc()
    usuario.acepto_terminos_en = usuario.acepto_terminos_en or ahora
    usuario.acepto_privacidad_en = usuario.acepto_privacidad_en or ahora
    db.add(usuario)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ---------- Avatar (en la etapa 1 es 2D; el 3D llega en la etapa 3) ----------

class AvatarIn(BaseModel):
    tipo_base: str = Field(pattern="^(persona|emoji|animal|objeto)$")
    configuracion: dict = Field(default_factory=dict, description="Colores, rasgos, etc. Lo define la app")

    @field_validator("configuracion")
    @classmethod
    def tamano(cls, v: dict) -> dict:
        import json
        if len(json.dumps(v)) > MAX_CONFIG_AVATAR:
            raise ValueError("La configuración del avatar es demasiado grande")
        return v


class AvatarOut(AvatarIn):
    actualizado_en: datetime | None = None


@router.get("/avatar", response_model=AvatarOut)
def ver_avatar(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> AvatarOut:
    a = db.get(Avatar, usuario.id)
    if a is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Todavía no has creado tu avatar")
    return AvatarOut(tipo_base=a.tipo_base, configuracion=a.configuracion, actualizado_en=a.actualizado_en)


@router.put("/avatar", response_model=AvatarOut)
def guardar_avatar(datos: AvatarIn, usuario: Usuario = Depends(usuario_actual),
                   db: Session = Depends(get_db)) -> AvatarOut:
    a = db.get(Avatar, usuario.id)
    if a is None:
        a = Avatar(usuario_id=usuario.id, tipo_base=datos.tipo_base,
                   configuracion={k: v for k, v in datos.configuracion.items() if k != "cosmeticos"},
                   actualizado_en=ahora_utc())
        db.add(a)
    else:
        # los accesorios puestos se cambian en /tienda/equipar; aquí se conservan
        cosmeticos = (a.configuracion or {}).get("cosmeticos")
        conf = {k: v for k, v in datos.configuracion.items() if k != "cosmeticos"}
        if cosmeticos:
            conf["cosmeticos"] = cosmeticos
        a.tipo_base, a.configuracion, a.actualizado_en = datos.tipo_base, conf, ahora_utc()
    db.commit()
    return AvatarOut(tipo_base=a.tipo_base, configuracion=a.configuracion, actualizado_en=a.actualizado_en)


# ---------- Uso diario ----------

class UsoOut(BaseModel):
    mensajes_enviados: int
    mensajes_restantes: int
    minutos_juego: int


@router.get("/cuenta/uso", response_model=UsoOut)
def uso(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> UsoOut:
    u = db.get(UsoDiario, (usuario.id, date.today()))
    enviados = u.mensajes_enviados if u else 0
    return UsoOut(mensajes_enviados=enviados,
                  mensajes_restantes=max(0, get_settings().mensajes_gratis_por_dia - enviados),
                  minutos_juego=u.minutos_juego if u else 0)


# ---------- Borrar cuenta (RF26) ----------

class BorrarIn(BaseModel):
    contrasena: str
    confirmacion: str = Field(description='Debe ser exactamente "BORRAR"')


@router.delete("/cuenta", status_code=status.HTTP_204_NO_CONTENT)
def borrar_cuenta(datos: BorrarIn, usuario: Usuario = Depends(usuario_actual),
                  db: Session = Depends(get_db)) -> Response:
    """Borra la cuenta y todos sus datos personales. No se puede deshacer.

    Las alertas de emergencia se conservan ANÓNIMAS (sin usuario ni ubicación), según la decisión
    de diseño de la base de datos (migración 02).
    """
    if datos.confirmacion != "BORRAR":
        raise HTTPException(422, 'Para confirmar escribe "BORRAR"')
    if not verificar_contrasena(datos.contrasena, usuario.contrasena_hash):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Contraseña incorrecta")

    uid = usuario.id
    # Anonimizar alertas (MySQL también lo hace con el trigger; aquí se hace explícito por seguridad)
    db.execute(update(Alerta).where(Alerta.usuario_id == uid).values(ubicacion=None, usuario_id=None))
    db.add(BitacoraAcceso(quien_usuario_id=None, accion="borrar", recurso="usuarios", recurso_id=uid,
                          titular_usuario_id=uid, motivo="El usuario borró su cuenta", creado_en=ahora_utc()))
    db.delete(usuario)  # el resto se borra en cascada en la base de datos
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
