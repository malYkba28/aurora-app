"""Punto de entrada del backend de Aurora.

Para arrancarlo:  uvicorn app.main:app --reload
Documentación interactiva:  http://127.0.0.1:8000/docs
"""

from fastapi import FastAPI

from .routers import animo, auth, chat, contactos, cuenta, cuestionarios, emergencia

app = FastAPI(
    title="Aurora API",
    version="0.2.0",
    description="Backend de Aurora, app de acompañamiento emocional con Rayito.",
)

app.include_router(auth.router)
app.include_router(animo.router)
app.include_router(contactos.router)
app.include_router(chat.router)
app.include_router(emergencia.router)
app.include_router(cuenta.router)
app.include_router(cuestionarios.router)


@app.get("/salud", tags=["Sistema"])
def salud() -> dict:
    """Comprueba que el servidor está encendido."""
    return {"estado": "ok"}
