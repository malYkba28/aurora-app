from tests.util import usuario_con_sesion


def agregar_contactos(client, h, n=2):
    return [client.post("/contactos", json={"nombre": f"Persona {i}", "telefono": f"327105000{i}"}, headers=h)
            .json()["id"] for i in range(n)]


def test_requiere_confirmacion(client):
    h = usuario_con_sesion(client)
    assert client.post("/emergencia", json={"confirmado": False}, headers=h).status_code == 422
    assert client.post("/emergencia", json={"confirmado": True}).status_code == 401


def test_activar_con_ubicacion_y_contactos(client):
    h = usuario_con_sesion(client)
    ids = agregar_contactos(client, h)
    r = client.post("/emergencia", json={"confirmado": True,
                                          "ubicacion": {"latitud": 21.5, "longitud": -104.9}}, headers=h)
    assert r.status_code == 201
    d = r.json()
    assert d["alerta_id"] and d["preguntar_aviso_contactos"] is True
    assert [c["id"] for c in d["contactos"]] == ids
    assert "nombre" in d["linea_crisis"]


def test_ubicacion_invalida(client):
    h = usuario_con_sesion(client)
    r = client.post("/emergencia", json={"confirmado": True, "ubicacion": {"latitud": 200, "longitud": 0}}, headers=h)
    assert r.status_code == 422


def test_sin_contactos_no_pregunta(client):
    h = usuario_con_sesion(client)
    d = client.post("/emergencia", json={"confirmado": True}, headers=h).json()
    assert d["preguntar_aviso_contactos"] is False and d["contactos"] == []


def test_avisar_contactos(client):
    h = usuario_con_sesion(client)
    ids = agregar_contactos(client, h, 3)
    alerta = client.post("/emergencia", json={"confirmado": True}, headers=h).json()["alerta_id"]
    r = client.post(f"/emergencia/{alerta}/contactos", json={"acepta": False}, headers=h).json()
    assert r["avisados"] == 0
    r = client.post(f"/emergencia/{alerta}/contactos", json={"acepta": True, "contacto_ids": ids[:1]}, headers=h)
    assert r.json()["avisados"] == 1
    # Después a todos: no duplica al que ya se avisó
    r = client.post(f"/emergencia/{alerta}/contactos", json={"acepta": True}, headers=h)
    assert r.json()["avisados"] == 3


def test_alerta_ajena(client):
    h1 = usuario_con_sesion(client, "a@x.com")
    h2 = usuario_con_sesion(client, "b@x.com")
    alerta = client.post("/emergencia", json={"confirmado": True}, headers=h1).json()["alerta_id"]
    assert client.post(f"/emergencia/{alerta}/contactos", json={"acepta": True}, headers=h2).status_code == 404


def test_funciona_sin_ia(client):
    """RNF03: el botón no depende de la API de Claude."""
    from app.main import app
    from app.rayito import get_cliente_ia
    app.dependency_overrides[get_cliente_ia] = lambda: None
    h = usuario_con_sesion(client)
    assert client.post("/emergencia", json={"confirmado": True}, headers=h).status_code == 201


def test_datos_sin_conexion(client):
    h = usuario_con_sesion(client)
    agregar_contactos(client, h, 1)
    d = client.get("/emergencia/datos-sin-conexion", headers=h).json()
    assert d["nombre_usuario"] == "Ana"
    assert len(d["contactos"]) == 1
    assert "{ubicacion}" in d["texto_sms"] and "Ana" in d["texto_sms"]
