"""Punto de entrada del backend de Aurora.

Para arrancarlo:  uvicorn app.main:app --reload
Documentación interactiva:  http://127.0.0.1:8000/docs
"""

from fastapi import Depends, FastAPI, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text
from sqlalchemy.orm import Session

from .config import get_settings, problemas_de_produccion
from .db import get_db

from .routers import admin, animo, auth, chat, citas, contactos, cuenta, cuestionarios, emergencia, juegos, mensajes, mis_datos, psicologos, soporte

_s = get_settings()
PRODUCCION = _s.entorno == "produccion"
if PRODUCCION and (faltan := problemas_de_produccion(_s)):
    # No se abre al público un servidor a medio configurar (por ejemplo, sin línea de crisis).
    raise RuntimeError("No se puede arrancar en producción:\n- " + "\n- ".join(faltan))

app = FastAPI(
    title="Aurora API",
    version="0.2.0",
    description="Backend de Aurora, app de acompañamiento emocional con Rayito.",
    # En producción no se publica la documentación interactiva
    docs_url=None if PRODUCCION else "/docs",
    redoc_url=None if PRODUCCION else "/redoc",
    openapi_url=None if PRODUCCION else "/openapi.json",
)

# CORS: necesario para la versión web de la app (Flutter web), que corre en otro puerto.
# Fuera de producción también se permite cualquier puerto de localhost.
_origenes = [o.strip() for o in _s.cors_origenes.split(",") if o.strip()]
app.add_middleware(
    CORSMiddleware,
    allow_origins=_origenes,
    allow_origin_regex=None if PRODUCCION else r"https?://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def encabezados_de_seguridad(request: Request, call_next):
    r = await call_next(request)
    r.headers["X-Content-Type-Options"] = "nosniff"
    r.headers["X-Frame-Options"] = "DENY"
    r.headers["Referrer-Policy"] = "no-referrer"
    r.headers["Cache-Control"] = "no-store"  # las respuestas tienen datos personales
    if PRODUCCION:
        r.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    return r

app.include_router(auth.router)
app.include_router(animo.router)
app.include_router(contactos.router)
app.include_router(chat.router)
app.include_router(emergencia.router)
app.include_router(cuenta.router)
app.include_router(cuestionarios.router)
app.include_router(citas.router)  # antes que psicologos: /psicologos/yo/... vs /psicologos/{id}
app.include_router(psicologos.router)
app.include_router(admin.router)
app.include_router(juegos.router)
app.include_router(mensajes.router)
app.include_router(soporte.router)
app.include_router(mis_datos.router)


@app.get("/salud", tags=["Sistema"])
def salud(response: Response, db: Session = Depends(get_db)) -> dict:
    """Para el proveedor de la nube: comprueba que el servidor y la base de datos responden."""
    try:
        db.execute(text("SELECT 1"))
        return {"estado": "ok", "base_de_datos": "ok"}
    except Exception:
        response.status_code = 503
        return {"estado": "error", "base_de_datos": "sin conexión"}
