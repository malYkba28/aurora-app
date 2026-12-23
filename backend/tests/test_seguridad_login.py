from datetime import timedelta

import pytest

from app.db import get_db
from app.main import app
from app.models import IntentoLogin
from app.security import ahora_utc

from .util import usuario_con_sesion


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


def entrar(client, usuario="ana@x.mx", contrasena="secreta123"):
    return client.post("/auth/login", json={"usuario": usuario, "contrasena": contrasena})


def test_bloquea_la_cuenta_tras_5_fallidos_y_avisa(client, db):
    h = usuario_con_sesion(client, correo="ana@x.mx")
    for _ in range(5):
        assert entrar(client, contrasena="mala-123").status_code == 401
    r = entrar(client)  # aun con la contraseña correcta
    assert r.status_code == 429 and "15 minutos" in r.json()["detail"]
    avisos = client.get("/notificaciones", headers=h).json()["notificaciones"]
    assert [a["titulo"] for a in avisos].count("Intentos de inicio de sesión") == 1
    # no se guarda el correo tal cual
    assert all("ana" not in i.cuenta for i in db.query(IntentoLogin).all())
    # pasados 15 minutos se puede volver a entrar
    for i in db.query(IntentoLogin).all():
        i.creado_en = ahora_utc() - timedelta(minutes=16)
    db.commit()
    assert entrar(client).status_code == 200


def test_entrar_bien_reinicia_la_cuenta(client):
    usuario_con_sesion(client, correo="ana@x.mx")
    for _ in range(4):
        entrar(client, contrasena="mala-123")
    assert entrar(client).status_code == 200
    for _ in range(4):
        assert entrar(client, contrasena="mala-123").status_code == 401
    assert entrar(client).status_code == 200


def test_cuenta_que_no_existe_tambien_se_limita(client):
    for _ in range(5):
        assert entrar(client, usuario="nadie@x.mx").status_code == 401
    assert entrar(client, usuario="NADIE@x.mx").status_code == 429


def test_limite_por_ip(client):
    usuario_con_sesion(client, correo="ana@x.mx")
    for i in range(20):  # 20 cuentas distintas desde la misma IP
        entrar(client, usuario=f"u{i}@x.mx")
    assert entrar(client).status_code == 429
