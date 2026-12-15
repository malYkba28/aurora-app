"""Botón de emergencia (RF14, RF14b, RF35, RNF03).

Este módulo NO depende de la IA: funciona aunque el chat o la API de Claude fallen.

Flujo en la app:
1. El usuario presiona el botón y CONFIRMA.
2. La app llama por teléfono a la línea de crisis y, al mismo tiempo, manda POST /emergencia
   con la ubicación. El backend registra la alerta.
3. La app pregunta si quiere avisar a sus contactos de confianza → POST /emergencia/{id}/contactos.
4. Sin internet (RF35), la app usa los datos guardados con GET /emergencia/datos-sin-conexion
   para llamar y mandar SMS desde el propio celular.

PENDIENTE: el envío real a la línea de crisis, autoridades y contactos (convenio y proveedor de SMS).
Por ahora los destinos quedan en estado "pendiente".
"""

import json

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..cifrado import cifrar, descifrar
from ..config import get_settings
from ..db import get_db
from ..models import Alerta, AlertaDestino, ContactoConfianza, Usuario
from ..security import ahora_utc
from .auth import usuario_actual

router = APIRouter(prefix="/emergencia", tags=["Botón de emergencia"])


class Ubicacion(BaseModel):
    latitud: float = Field(ge=-90, le=90)
    longitud: float = Field(ge=-180, le=180)
    precision_metros: float | None = Field(default=None, ge=0)


class EmergenciaIn(BaseModel):
    confirmado: bool = Field(description="Debe ser true: el usuario confirmó en la pantalla (evita toques accidentales)")
    ubicacion: Ubicacion | None = None


class LineaCrisis(BaseModel):
    nombre: str
    telefono: str | None


class ContactoBreve(BaseModel):
    id: int
    nombre: str
    telefono: str


class EmergenciaOut(BaseModel):
    alerta_id: int
    linea_crisis: LineaCrisis
    contactos: list[ContactoBreve]
    preguntar_aviso_contactos: bool


class AvisoContactosIn(BaseModel):
    acepta: bool
    contacto_ids: list[int] | None = Field(default=None, description="Si se omite, se avisa a todos")


class AvisoContactosOut(BaseModel):
    avisados: int
    mensaje: str


class DatosSinConexion(BaseModel):
    """Lo que la app guarda en el celular para usar el botón sin internet."""
    nombre_usuario: str
    linea_crisis: LineaCrisis
    contactos: list[ContactoBreve]
    texto_sms: str


def _linea() -> LineaCrisis:
    s = get_settings()
    return LineaCrisis(nombre=s.linea_crisis_nombre, telefono=s.linea_crisis_telefono)


def _contactos(db: Session, usuario_id: int) -> list[ContactoConfianza]:
    return list(db.scalars(select(ContactoConfianza).where(ContactoConfianza.usuario_id == usuario_id)
                           .order_by(ContactoConfianza.id)).all())


def _breve(c: ContactoConfianza) -> ContactoBreve:
    return ContactoBreve(id=c.id, nombre=descifrar(c.nombre), telefono=descifrar(c.telefono))


@router.post("", response_model=EmergenciaOut, status_code=status.HTTP_201_CREATED)
def activar(datos: EmergenciaIn, usuario: Usuario = Depends(usuario_actual),
            db: Session = Depends(get_db)) -> EmergenciaOut:
    if not datos.confirmado:
        raise HTTPException(422, "Falta la confirmación del usuario")

    ubicacion = cifrar(json.dumps(datos.ubicacion.model_dump())) if datos.ubicacion else None
    alerta = Alerta(usuario_id=usuario.id, origen="boton", nivel="muy_alto", tipo_riesgo="no_especificado",
                    consentimiento_usuario=True, ubicacion=ubicacion, creado_en=ahora_utc())
    db.add(alerta)
    db.flush()
    db.add(AlertaDestino(alerta_id=alerta.id, destino="linea_crisis", medio="llamada"))
    db.commit()

    contactos = _contactos(db, usuario.id)
    return EmergenciaOut(alerta_id=alerta.id, linea_crisis=_linea(), contactos=[_breve(c) for c in contactos],
                         preguntar_aviso_contactos=bool(contactos))


@router.post("/{alerta_id}/contactos", response_model=AvisoContactosOut)
def avisar_contactos(alerta_id: int, datos: AvisoContactosIn, usuario: Usuario = Depends(usuario_actual),
                     db: Session = Depends(get_db)) -> AvisoContactosOut:
    alerta = db.get(Alerta, alerta_id)
    if alerta is None or alerta.usuario_id != usuario.id or alerta.origen != "boton":
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Alerta no encontrada")
    if not datos.acepta:
        return AvisoContactosOut(avisados=0, mensaje="Está bien, no avisaremos a tus contactos.")

    contactos = _contactos(db, usuario.id)
    if datos.contacto_ids is not None:
        pedidos = set(datos.contacto_ids)
        contactos = [c for c in contactos if c.id in pedidos]
    ya_avisados = set(db.scalars(select(AlertaDestino.contacto_id).where(
        AlertaDestino.alerta_id == alerta.id, AlertaDestino.destino == "contacto_confianza")).all())
    nuevos = [c for c in contactos if c.id not in ya_avisados]
    for c in nuevos:
        db.add(AlertaDestino(alerta_id=alerta.id, destino="contacto_confianza", contacto_id=c.id, medio="sms"))
    db.commit()
    total = len(ya_avisados) + len(nuevos)
    if total == 0:
        return AvisoContactosOut(avisados=0, mensaje="No tienes contactos de confianza registrados.")
    return AvisoContactosOut(avisados=total, mensaje=f"Avisaremos a {total} contacto(s) de confianza.")


@router.get("/datos-sin-conexion", response_model=DatosSinConexion)
def datos_sin_conexion(usuario: Usuario = Depends(usuario_actual), db: Session = Depends(get_db)) -> DatosSinConexion:
    """La app debe pedir esto al iniciar sesión y cada vez que cambien los contactos, y guardarlo cifrado."""
    nombre = usuario.nombre.split()[0]
    return DatosSinConexion(
        nombre_usuario=nombre,
        linea_crisis=_linea(),
        contactos=[_breve(c) for c in _contactos(db, usuario.id)],
        # La app reemplaza {ubicacion} por el enlace del mapa al momento de mandar el SMS
        texto_sms=(f"{nombre} activó el botón de emergencia de Aurora y necesita apoyo. "
                   f"Por favor comunícate con {nombre} lo antes posible. Ubicación: {{ubicacion}}"),
    )
