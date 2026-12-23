"""Punto de entrada del backend de Aurora.

Para arrancarlo:  uvicorn app.main:app --reload
Documentación interactiva:  http://127.0.0.1:8000/docs
"""

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .config import get_settings

from .routers import admin, animo, auth, chat, citas, contactos, cuenta, cuestionarios, emergencia, juegos, mensajes, mis_datos, psicologos, soporte

app = FastAPI(
    title="Aurora API",
    version="0.2.0",
    description="Backend de Aurora, app de acompañamiento emocional con Rayito.",
)

# CORS: necesario para la versión web de la app (Flutter web), que corre en otro puerto
_origenes = [o.strip() for o in get_settings().cors_origenes.split(",") if o.strip()]
app.add_middleware(
    CORSMiddleware,
    allow_origins=_origenes,
    allow_origin_regex=r"https?://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_methods=["*"],
    allow_headers=["*"],
)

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
def salud() -> dict:
    """Comprueba que el servidor está encendido."""
    return {"estado": "ok"}
