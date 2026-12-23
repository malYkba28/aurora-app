import os
import subprocess
import sys
from pathlib import Path

from app.config import Settings, problemas_de_produccion

BASE = dict(database_url="mysql+pymysql://aurora_app:x@db:3306/aurora", jwt_secret="x" * 40,
            data_encryption_key="MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=", entorno="produccion",
            requerir_ine=True, requerir_cuestionario=True, linea_crisis_nombre="Línea de la Vida",
            linea_crisis_telefono="8009112000", cors_origenes="https://app.aurora.mx")


def test_produccion_lista():
    assert problemas_de_produccion(Settings(**BASE, _env_file=None)) == []


def test_produccion_detecta_lo_que_falta():
    s = Settings(**{**BASE, "requerir_ine": False, "linea_crisis_telefono": None,
                    "cors_origenes": "http://localhost:8080", "database_url": "mysql+pymysql://root:x@h/aurora_pruebas"},
                 _env_file=None)
    p = problemas_de_produccion(s)
    assert len(p) == 5, p


def test_no_arranca_en_produccion_a_medio_configurar():
    env = {**os.environ, "ENTORNO": "produccion", "DATABASE_URL": "sqlite://", "REQUERIR_INE": "false",
           "AURORA_ENV_FILE": "/no/existe"}
    r = subprocess.run([sys.executable, "-c", "import app.main"], cwd=Path(__file__).resolve().parents[1], env=env,
                       capture_output=True, text=True)
    assert r.returncode != 0 and "No se puede arrancar en producción" in r.stderr
    assert "REQUERIR_INE" in r.stderr and "LINEA_CRISIS_TELEFONO" in r.stderr


def test_en_produccion_no_hay_docs_y_lleva_hsts():
    env = {**os.environ, **{k.upper(): str(v) for k, v in BASE.items()}, "DATABASE_URL": "sqlite://",
           "AURORA_ENV_FILE": "/no/existe"}
    codigo = ("from fastapi.testclient import TestClient; from app.main import app; c = TestClient(app);"
              "print(c.get('/docs').status_code, c.get('/openapi.json').status_code,"
              " 'max-age' in c.get('/salud').headers.get('Strict-Transport-Security', ''))")
    r = subprocess.run([sys.executable, "-c", codigo], cwd=Path(__file__).resolve().parents[1], env=env,
                       capture_output=True, text=True)
    assert r.stdout.split() == ["404", "404", "True"], r.stderr
