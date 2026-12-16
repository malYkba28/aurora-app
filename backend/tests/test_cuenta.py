from app.routers.cuenta import siguiente_paso
from tests.util import usuario_con_sesion


def test_siguiente_paso_en_orden():
    base = {"ine_verificada": False, "acepto_terminos": False, "avatar_creado": False}
    assert siguiente_paso(base) == "verificar_ine"
    assert siguiente_paso({**base, "ine_verificada": True}) == "aceptar_terminos"
    assert siguiente_paso({**base, "ine_verificada": True, "acepto_terminos": True}) == "crear_avatar"
    assert siguiente_paso({"ine_verificada": True, "acepto_terminos": True, "avatar_creado": True}) == "listo"
    # En desarrollo, sin proveedor de INE, se puede saltar ese paso
    assert siguiente_paso({**base, "requerir_ine": False}) == "aceptar_terminos"
    assert siguiente_paso({"ine_verificada": True, "acepto_terminos": True, "cuestionario_completado": False,
                           "avatar_creado": False}) == "cuestionario"


def test_estado_inicial(client):
    h = usuario_con_sesion(client, edad=17)
    d = client.get("/cuenta/estado", headers=h).json()
    assert d["siguiente_paso"] == "datos_tutor" and d["es_menor"] is True  # 17 años: primero el tutor


def test_aceptar_terminos(client):
    h = usuario_con_sesion(client)
    assert client.post("/cuenta/aceptar-terminos", json={"terminos": True, "privacidad": False},
                       headers=h).status_code == 422
    assert client.post("/cuenta/aceptar-terminos", json={"terminos": True, "privacidad": True},
                       headers=h).status_code == 204
    assert client.get("/cuenta/estado", headers=h).json()["acepto_terminos"] is True


def test_avatar(client):
    h = usuario_con_sesion(client)
    assert client.get("/avatar", headers=h).status_code == 404
    r = client.put("/avatar", json={"tipo_base": "animal", "configuracion": {"color": "#FFD36E", "animal": "zorro"}},
                   headers=h)
    assert r.status_code == 200
    r = client.put("/avatar", json={"tipo_base": "objeto", "configuracion": {}}, headers=h)
    assert client.get("/avatar", headers=h).json()["tipo_base"] == "objeto"
    assert client.get("/cuenta/estado", headers=h).json()["avatar_creado"] is True


def test_avatar_invalido(client):
    h = usuario_con_sesion(client)
    assert client.put("/avatar", json={"tipo_base": "dragon"}, headers=h).status_code == 422
    grande = {"x": "a" * 5000}
    assert client.put("/avatar", json={"tipo_base": "emoji", "configuracion": grande}, headers=h).status_code == 422


def test_uso_diario(client):
    h = usuario_con_sesion(client)
    assert client.get("/cuenta/uso", headers=h).json()["mensajes_restantes"] == 20
    conv = client.post("/chat/conversaciones", headers=h).json()["id"]
    client.post(f"/chat/conversaciones/{conv}/mensajes", json={"texto": "hola"}, headers=h)
    d = client.get("/cuenta/uso", headers=h).json()
    assert d["mensajes_enviados"] == 1 and d["mensajes_restantes"] == 19


def test_borrar_cuenta(client):
    h = usuario_con_sesion(client)
    client.post("/animo", json={"valor": 3, "nota": "x"}, headers=h)
    client.post("/contactos", json={"nombre": "Mamá", "telefono": "3271050000"}, headers=h)
    conv = client.post("/chat/conversaciones", headers=h).json()["id"]
    client.post(f"/chat/conversaciones/{conv}/mensajes", json={"texto": "ya decidi"}, headers=h)
    client.post("/emergencia", json={"confirmado": True, "ubicacion": {"latitud": 21.5, "longitud": -104.9}},
                headers=h)

    assert client.request("DELETE", "/cuenta", json={"contrasena": "secreta123", "confirmacion": "borrar"},
                          headers=h).status_code == 422
    assert client.request("DELETE", "/cuenta", json={"contrasena": "otra12345", "confirmacion": "BORRAR"},
                          headers=h).status_code == 401
    assert client.request("DELETE", "/cuenta", json={"contrasena": "secreta123", "confirmacion": "BORRAR"},
                          headers=h).status_code == 204

    # La sesión deja de servir y ya no se puede iniciar sesión
    assert client.get("/auth/yo", headers=h).status_code == 401
    assert client.post("/auth/login", json={"usuario": "ana@example.com", "contrasena": "secreta123"}).status_code == 401
    # El correo queda libre para registrarse otra vez
    from tests.util import fecha_con_edad
    assert client.post("/auth/registro", json={"nombre": "Ana", "correo": "ana@example.com", "contrasena": "nueva1234",
                                                "fecha_nacimiento": fecha_con_edad(20)}).status_code == 201


def test_borrar_cuenta_conserva_alertas_anonimas(client):
    from app.db import get_db
    from app.main import app
    from app.models import Alerta, ContactoConfianza, MensajeIA, RegistroAnimo

    h = usuario_con_sesion(client)
    client.post("/animo", json={"valor": 3}, headers=h)
    client.post("/contactos", json={"nombre": "Mamá", "telefono": "3271050000"}, headers=h)
    alerta = client.post("/emergencia", json={"confirmado": True, "ubicacion": {"latitud": 1, "longitud": 1}},
                         headers=h).json()["alerta_id"]
    client.post(f"/emergencia/{alerta}/contactos", json={"acepta": True}, headers=h)
    client.request("DELETE", "/cuenta", json={"contrasena": "secreta123", "confirmacion": "BORRAR"}, headers=h)

    db = next(app.dependency_overrides[get_db]())
    a = db.get(Alerta, alerta)
    assert a is not None and a.usuario_id is None and a.ubicacion is None and a.nivel == "muy_alto"
    assert db.query(RegistroAnimo).count() == 0
    assert db.query(ContactoConfianza).count() == 0
    assert db.query(MensajeIA).count() == 0


def test_cors_permite_localhost(client):
    r = client.options("/auth/login", headers={"Origin": "http://localhost:5173",
                                               "Access-Control-Request-Method": "POST"})
    assert r.headers.get("access-control-allow-origin") == "http://localhost:5173"
    r = client.options("/auth/login", headers={"Origin": "https://sitio-malo.com",
                                               "Access-Control-Request-Method": "POST"})
    assert "access-control-allow-origin" not in r.headers


def test_cuestionario_se_puede_saltar_en_desarrollo(client, monkeypatch):
    from app.config import get_settings
    h = usuario_con_sesion(client)
    client.post("/cuenta/aceptar-terminos", json={"terminos": True, "privacidad": True}, headers=h)
    monkeypatch.setattr(get_settings(), "requerir_ine", False)
    assert client.get("/cuenta/estado", headers=h).json()["siguiente_paso"] == "cuestionario"
    monkeypatch.setattr(get_settings(), "requerir_cuestionario", False)
    assert client.get("/cuenta/estado", headers=h).json()["siguiente_paso"] == "crear_avatar"
