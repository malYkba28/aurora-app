import pytest

from app.db import get_db
from app.main import app
from app.models import ReporteRespuesta, Tutor

from .util import usuario_con_sesion


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


def test_menor_primero_registra_tutor(client, db):
    h = usuario_con_sesion(client, edad=16)
    e = client.get("/cuenta/estado", headers=h).json()
    assert e["es_menor"] is True and e["tutor_registrado"] is False and e["siguiente_paso"] == "datos_tutor"
    assert client.get("/cuenta/tutor", headers=h).status_code == 404

    sin_permiso = client.put("/cuenta/tutor", headers=h, json={"nombre": "María López", "telefono": "3271000000",
                                                               "consentimiento": False})
    assert sin_permiso.status_code == 422
    mal_tel = client.put("/cuenta/tutor", headers=h, json={"nombre": "María López", "telefono": "12",
                                                           "consentimiento": True})
    assert mal_tel.status_code == 422

    r = client.put("/cuenta/tutor", headers=h, json={"nombre": "  María   López ", "telefono": "327 100 0000",
                                                     "consentimiento": True})
    assert r.status_code == 200
    assert r.json() == {"nombre": "María López", "telefono": "3271000000", "consentimiento_dado": True,
                        "ine_verificada": False}
    assert client.get("/cuenta/estado", headers=h).json()["siguiente_paso"] != "datos_tutor"
    t = db.query(Tutor).one()
    assert b"Mar" not in t.nombre_tutor and b"327" not in t.telefono_tutor  # cifrado

    # editar no duplica
    client.put("/cuenta/tutor", headers=h, json={"nombre": "Juan Pérez", "telefono": "3271000001", "consentimiento": True})
    assert db.query(Tutor).count() == 1
    assert client.get("/cuenta/tutor", headers=h).json()["nombre"] == "Juan Pérez"


def test_adulto_no_registra_tutor(client):
    h = usuario_con_sesion(client)
    assert client.get("/cuenta/estado", headers=h).json()["siguiente_paso"] != "datos_tutor"
    r = client.put("/cuenta/tutor", headers=h, json={"nombre": "María López", "telefono": "3271000000",
                                                     "consentimiento": True})
    assert r.status_code == 409


def test_borrar_cuenta_borra_tutor(client, db):
    h = usuario_con_sesion(client, edad=17)
    client.put("/cuenta/tutor", headers=h, json={"nombre": "María López", "telefono": "3271000000", "consentimiento": True})
    assert client.request("DELETE", "/cuenta", headers=h,
                          json={"contrasena": "secreta123", "confirmacion": "BORRAR"}).status_code == 204
    assert db.query(Tutor).count() == 0


def _respuesta_de_rayito(client, h):
    c = client.post("/chat/conversaciones", headers=h).json()["id"]
    r = client.post(f"/chat/conversaciones/{c}/mensajes", headers=h, json={"texto": "hola"}).json()
    return r["mensaje_usuario"]["id"], r["respuesta"]["id"]


def test_reportar_respuesta_de_rayito(client, db, ia):
    h = usuario_con_sesion(client)
    mio, de_rayito = _respuesta_de_rayito(client, h)
    r = client.post(f"/chat/mensajes/{de_rayito}/reporte", headers=h,
                    json={"motivo": "riesgosa", "comentario": "  me dijo algo raro "})
    assert r.status_code == 201
    rep = db.query(ReporteRespuesta).one()
    assert rep.motivo == "riesgosa" and b"raro" not in rep.comentario
    otra = client.post(f"/chat/mensajes/{de_rayito}/reporte", headers=h, json={"motivo": "otra"})
    assert "Ya habías" in otra.json()["mensaje"] and db.query(ReporteRespuesta).count() == 1
    # no se pueden reportar mensajes propios, ajenos ni motivos inventados
    assert client.post(f"/chat/mensajes/{mio}/reporte", headers=h, json={"motivo": "otra"}).status_code == 404
    assert client.post(f"/chat/mensajes/{de_rayito}/reporte", headers=h, json={"motivo": "feo"}).status_code == 422
    h2 = usuario_con_sesion(client, correo="otra@x.mx")
    assert client.post(f"/chat/mensajes/{de_rayito}/reporte", headers=h2, json={"motivo": "otra"}).status_code == 404
