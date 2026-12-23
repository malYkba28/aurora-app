"""Registro, inicio de sesión y sesiones (RF01, RF23, RF25)."""

from datetime import date, timedelta

import jwt
import hashlib
import hmac

from fastapi import APIRouter, Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import delete, func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..config import get_settings
from ..db import get_db
from ..models import IntentoLogin, Sesion, Usuario
from ..notificar import notificar
from ..schemas import LoginIn, RefreshIn, RegistroIn, TokensOut, UsuarioOut
from ..security import (
    ahora_utc,
    crear_access_token,
    hash_token,
    hashear_contrasena,
    leer_access_token,
    nuevo_refresh_token,
    verificar_contrasena,
)

router = APIRouter(prefix="/auth", tags=["Autenticación"])
_bearer = HTTPBearer(auto_error=False)

_CREDENCIALES_INVALIDAS = HTTPException(
    status_code=status.HTTP_401_UNAUTHORIZED,
    detail="Correo, teléfono o contraseña incorrectos",
)


def calcular_edad(nacimiento: date, hoy: date | None = None) -> int:
    hoy = hoy or date.today()
    return hoy.year - nacimiento.year - ((hoy.month, hoy.day) < (nacimiento.month, nacimiento.day))


def _usuario_out(u: Usuario) -> UsuarioOut:
    s = get_settings()
    return UsuarioOut(
        id=u.id,
        nombre=u.nombre,
        correo=u.correo,
        telefono=u.telefono,
        rol=u.rol,
        ine_verificada=u.ine_verificada,
        es_menor=calcular_edad(u.fecha_nacimiento) < s.edad_mayoria,
    )


def _emitir_tokens(db: Session, usuario: Usuario, dispositivo: str | None) -> TokensOut:
    s = get_settings()
    refresh, refresh_hash = nuevo_refresh_token()
    db.add(
        Sesion(
            usuario_id=usuario.id,
            token_hash=refresh_hash,
            dispositivo=dispositivo,
            expira_en=ahora_utc() + timedelta(days=s.refresh_token_dias),
        )
    )
    db.commit()
    return TokensOut(
        access_token=crear_access_token(usuario.id, usuario.rol),
        refresh_token=refresh,
        expira_en_segundos=s.access_token_minutos * 60,
    )


def usuario_actual(
    cred: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> Usuario:
    """Dependencia para rutas que requieren haber iniciado sesión."""
    no_autorizado = HTTPException(status.HTTP_401_UNAUTHORIZED, "Sesión inválida o vencida")
    if cred is None:
        raise no_autorizado
    try:
        datos = leer_access_token(cred.credentials)
    except jwt.InvalidTokenError:
        raise no_autorizado
    usuario = db.get(Usuario, int(datos["sub"]))
    if usuario is None or usuario.estado != "activo":
        raise no_autorizado
    return usuario


@router.post("/registro", response_model=UsuarioOut, status_code=status.HTTP_201_CREATED)
def registro(datos: RegistroIn, db: Session = Depends(get_db)) -> UsuarioOut:
    s = get_settings()
    edad = calcular_edad(datos.fecha_nacimiento)
    if datos.fecha_nacimiento > date.today() or edad > 120:
        raise HTTPException(422, "Fecha de nacimiento inválida")
    if edad < s.edad_minima:
        raise HTTPException(
            422,
            f"Aurora es para personas de {s.edad_minima} años o más",
        )

    usuario = Usuario(
        nombre=datos.nombre,
        correo=datos.correo,
        telefono=datos.telefono,
        contrasena_hash=hashear_contrasena(datos.contrasena),
        fecha_nacimiento=datos.fecha_nacimiento,
    )
    db.add(usuario)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status.HTTP_409_CONFLICT, "Ese correo o teléfono ya está registrado")
    db.refresh(usuario)
    return _usuario_out(usuario)


def _huella(valor: str) -> str:
    """No se guarda el correo ni la IP tal cual, solo una huella con la clave del servidor."""
    return hmac.new(get_settings().jwt_secret.encode(), valor.encode(), hashlib.sha256).hexdigest()


def _fallidos(db: Session, campo, valor: str, desde) -> int:
    return db.scalar(select(func.count(IntentoLogin.id)).where(
        campo == valor, IntentoLogin.exito.is_(False), IntentoLogin.creado_en >= desde)) or 0


@router.post("/login", response_model=TokensOut)
def login(datos: LoginIn, request: Request, db: Session = Depends(get_db)) -> TokensOut:
    s = get_settings()
    ident = datos.usuario.strip()
    cuenta = _huella(ident.lower())
    ip = _huella(request.client.host if request.client else "?")
    ahora = ahora_utc()
    desde = ahora - timedelta(minutes=s.minutos_bloqueo_login)
    db.execute(delete(IntentoLogin).where(IntentoLogin.creado_en < ahora - timedelta(days=1)))  # limpieza

    # Límite de intentos fallidos (por cuenta y por IP) para frenar a quien intenta adivinar contraseñas.
    if (_fallidos(db, IntentoLogin.cuenta, cuenta, desde) >= s.max_intentos_por_cuenta
            or _fallidos(db, IntentoLogin.ip, ip, desde) >= s.max_intentos_por_ip):
        db.commit()
        raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS,
                            f"Demasiados intentos. Espera {s.minutos_bloqueo_login} minutos e inténtalo de nuevo.")

    usuario = db.scalars(
        select(Usuario).where(or_(Usuario.correo == ident.lower(), Usuario.telefono == ident))
    ).first()

    # Se verifica siempre la contraseña (aunque no exista el usuario) para no revelar qué cuentas existen
    ok = verificar_contrasena(datos.contrasena, usuario.contrasena_hash if usuario else None)
    if not usuario or not ok or usuario.estado != "activo":
        previos = _fallidos(db, IntentoLogin.cuenta, cuenta, desde)
        db.add(IntentoLogin(cuenta=cuenta, ip=ip, exito=False, creado_en=ahora))
        if usuario is not None and previos + 1 == s.max_intentos_por_cuenta:  # se avisa una vez, al bloquear
            notificar(db, usuario.id, "sistema", "Intentos de inicio de sesión",
                      "Alguien intentó entrar a tu cuenta varias veces con una contraseña incorrecta. "
                      "Si no fuiste tú, cambia tu contraseña.")
        db.commit()
        raise _CREDENCIALES_INVALIDAS
    # Al entrar bien se borran los fallidos de esa cuenta
    db.execute(delete(IntentoLogin).where(IntentoLogin.cuenta == cuenta))
    db.add(IntentoLogin(cuenta=cuenta, ip=ip, exito=True, creado_en=ahora))
    return _emitir_tokens(db, usuario, datos.dispositivo)


@router.post("/refresh", response_model=TokensOut)
def refresh(datos: RefreshIn, db: Session = Depends(get_db)) -> TokensOut:
    """Cambia un refresh token por uno nuevo (el anterior deja de servir)."""
    sesion = db.scalars(select(Sesion).where(Sesion.token_hash == hash_token(datos.refresh_token))).first()
    if sesion is None or sesion.revocado_en is not None or sesion.expira_en <= ahora_utc():
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Sesión inválida o vencida")
    usuario = db.get(Usuario, sesion.usuario_id)
    if usuario is None or usuario.estado != "activo":
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Sesión inválida o vencida")
    sesion.revocado_en = ahora_utc()
    return _emitir_tokens(db, usuario, sesion.dispositivo)


@router.post("/logout", status_code=status.HTTP_204_NO_CONTENT)
def logout(datos: RefreshIn, db: Session = Depends(get_db)) -> None:
    sesion = db.scalars(select(Sesion).where(Sesion.token_hash == hash_token(datos.refresh_token))).first()
    if sesion is not None and sesion.revocado_en is None:
        sesion.revocado_en = ahora_utc()
        db.commit()


@router.get("/yo", response_model=UsuarioOut)
def yo(usuario: Usuario = Depends(usuario_actual)) -> UsuarioOut:
    return _usuario_out(usuario)
