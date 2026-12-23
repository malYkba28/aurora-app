import pytest

from app.db import get_db
from app.main import app
from app.models import Soporte

from .test_psicologos import hacer_admin
from .util import usuario_con_sesion


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


def test_preguntas_frecuentes(client):
    p = client.get("/ayuda/preguntas").json()
    assert len(p) >= 5 and p[0]["pregunta"].startswith("¿Aurora sustituye")


def test_soporte_de_ida_y_vuelta(client, db):
    hu = usuario_con_sesion(client, correo="ana@x.mx")
    assert client.post("/soporte", headers=hu, json={"tema": "magia", "mensaje": "hola hola"}).status_code == 422
    assert client.post("/soporte", headers=hu, json={"tema": "app", "mensaje": "hi"}).status_code == 422
    s = client.post("/soporte", headers=hu, json={"tema": "citas", "mensaje": " No puedo agendar mi cita "}).json()
    assert s["estado"] == "abierto" and s["mensaje"] == "No puedo agendar mi cita"
    assert b"agendar" not in db.query(Soporte).one().mensaje
    assert client.get("/admin/soporte", headers=hu).status_code == 403
    usuario_con_sesion(client, correo="admin@x.mx", edad=30)
    hacer_admin(db, "admin@x.mx")
    tok = client.post("/auth/login", json={"usuario": "admin@x.mx", "contrasena": "secreta123"}).json()["access_token"]
    ha = {"Authorization": f"Bearer {tok}"}
    bandeja = client.get("/admin/soporte", headers=ha).json()
    assert len(bandeja) == 1 and bandeja[0]["correo"] == "ana@x.mx"
    r = client.post(f"/admin/soporte/{s['id']}/respuesta", headers=ha, json={"respuesta": "Ya quedó, intenta de nuevo"})
    assert r.json()["estado"] == "respondido"
    mios = client.get("/soporte", headers=hu).json()
    assert mios[0]["respuesta"] == "Ya quedó, intenta de nuevo"
    assert client.get("/notificaciones", headers=hu).json()["notificaciones"][0]["titulo"] == "Soporte"
    assert client.get("/admin/soporte", headers=ha).json() == []


def test_maximo_5_abiertos(client):
    hu = usuario_con_sesion(client)
    for i in range(5):
        assert client.post("/soporte", headers=hu, json={"tema": "otro", "mensaje": f"mensaje {i}"}).status_code == 201
    assert client.post("/soporte", headers=hu, json={"tema": "otro", "mensaje": "uno más"}).status_code == 409
