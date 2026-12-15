"""Configuración de las pruebas: usan una base SQLite en memoria, no tu MySQL."""

import os

os.environ.setdefault("DATABASE_URL", "sqlite://")
os.environ.setdefault("JWT_SECRET", "clave-solo-para-pruebas-0123456789abcdef")
os.environ.setdefault("DATA_ENCRYPTION_KEY", "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=")
os.environ["ANTHROPIC_API_KEY"] = ""

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, event
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.db import Base, get_db
from app.main import app
from app.rayito import Clasificacion, get_cliente_ia


class IAFalsa:
    """Imita a la API de Claude. Decide el riesgo por palabras clave SOLO para las pruebas."""

    modelo_chat = "modelo-falso"

    def __init__(self):
        self.llamadas_responder = []
        self.fallar_clasificacion = False

    def clasificar(self, historial):
        if self.fallar_clasificacion:
            return None
        ultimo = historial[-1]["content"].lower()
        if "ya decidi" in ultimo:
            return Clasificacion("muy_alto", "intencion_suicida", "falso-preciso")
        if "no despertar" in ultimo:
            return Clasificacion("moderado", "pensamientos_muerte", "falso-preciso")
        return Clasificacion("sin_riesgo", "ninguno", "falso-rapido")

    def responder(self, system, historial):
        self.llamadas_responder.append((system, historial))
        return "Hola, soy Rayito"


@pytest.fixture()
def ia():
    return IAFalsa()


@pytest.fixture()
def client(ia):
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    # Igual que MySQL: SQLite respeta las llaves foráneas (borrado en cascada)
    event.listen(engine, "connect", lambda con, _: con.execute("PRAGMA foreign_keys=ON"))
    Base.metadata.create_all(engine)
    TestingSession = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)

    def _get_db():
        db = TestingSession()
        try:
            yield db
        finally:
            db.close()

    app.dependency_overrides[get_db] = _get_db
    app.dependency_overrides[get_cliente_ia] = lambda: ia
    with TestClient(app) as c:
        yield c
    app.dependency_overrides.clear()
