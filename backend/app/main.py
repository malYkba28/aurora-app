"""Punto de entrada del backend de Aurora.

Para arrancarlo:  uvicorn app.main:app --reload
Documentación interactiva:  http://127.0.0.1:8000/docs
"""

from fastapi import FastAPI

from .routers import auth

app = FastAPI(
    title="Aurora API",
    version="0.1.0",
    description="Backend de Aurora, app de acompañamiento emocional con Rayito.",
)

app.include_router(auth.router)


@app.get("/salud", tags=["Sistema"])
def salud() -> dict:
    """Comprueba que el servidor está encendido."""
    return {"estado": "ok"}
