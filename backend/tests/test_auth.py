from datetime import date

from app.routers.auth import calcular_edad


def fecha_con_edad(anios: int) -> str:
    hoy = date.today()
    try:
        return hoy.replace(year=hoy.year - anios).isoformat()
    except ValueError:  # 29 de febrero
        return hoy.replace(year=hoy.year - anios, day=28).isoformat()


def registrar(client, **cambios):
    datos = {
        "nombre": "Ana López",
        "correo": "ana@example.com",
        "contrasena": "secreta123",
        "fecha_nacimiento": fecha_con_edad(20),
    }
    datos.update(cambios)
    return client.post("/auth/registro", json=datos)


def test_salud(client):
    r = client.get("/salud")
    assert r.json() == {"estado": "ok", "base_de_datos": "ok"}
    assert r.headers["X-Content-Type-Options"] == "nosniff" and r.headers["Cache-Control"] == "no-store"


def test_calcular_edad():
    assert calcular_edad(date(2010, 6, 15), hoy=date(2026, 6, 14)) == 15
    assert calcular_edad(date(2010, 6, 15), hoy=date(2026, 6, 15)) == 16


def test_registro_adulto(client):
    r = registrar(client)
    assert r.status_code == 201
    cuerpo = r.json()
    assert cuerpo["correo"] == "ana@example.com"
    assert cuerpo["es_menor"] is False
    assert cuerpo["ine_verificada"] is False
    assert "contrasena" not in cuerpo and "contrasena_hash" not in cuerpo


def test_registro_16_anios_es_menor(client):
    r = registrar(client, fecha_nacimiento=fecha_con_edad(16))
    assert r.status_code == 201
    assert r.json()["es_menor"] is True


def test_registro_15_anios_rechazado(client):
    r = registrar(client, fecha_nacimiento=fecha_con_edad(15))
    assert r.status_code == 422
    assert "16" in r.json()["detail"]


def test_registro_sin_correo_ni_telefono(client):
    r = registrar(client, correo=None)
    assert r.status_code == 422


def test_registro_con_telefono(client):
    r = registrar(client, correo=None, telefono="327 105 0000")
    assert r.status_code == 201
    assert r.json()["telefono"] == "3271050000"


def test_contrasena_debil(client):
    assert registrar(client, contrasena="soloLetras").status_code == 422
    assert registrar(client, contrasena="corta1").status_code == 422


def test_correo_duplicado(client):
    assert registrar(client).status_code == 201
    r = registrar(client, correo="ANA@example.com")
    assert r.status_code == 409


def test_login_y_yo(client):
    registrar(client)
    r = client.post("/auth/login", json={"usuario": "Ana@Example.com", "contrasena": "secreta123"})
    assert r.status_code == 200
    tokens = r.json()
    yo = client.get("/auth/yo", headers={"Authorization": f"Bearer {tokens['access_token']}"})
    assert yo.status_code == 200
    assert yo.json()["nombre"] == "Ana López"


def test_login_con_telefono(client):
    registrar(client, correo=None, telefono="3271050000")
    r = client.post("/auth/login", json={"usuario": "3271050000", "contrasena": "secreta123"})
    assert r.status_code == 200


def test_login_contrasena_incorrecta_y_usuario_inexistente(client):
    registrar(client)
    mal = client.post("/auth/login", json={"usuario": "ana@example.com", "contrasena": "otra12345"})
    no_existe = client.post("/auth/login", json={"usuario": "nadie@example.com", "contrasena": "secreta123"})
    assert mal.status_code == no_existe.status_code == 401
    # El mensaje es igual en los dos casos, para no revelar qué correos existen
    assert mal.json()["detail"] == no_existe.json()["detail"]


def test_yo_sin_token(client):
    assert client.get("/auth/yo").status_code == 401
    assert client.get("/auth/yo", headers={"Authorization": "Bearer basura"}).status_code == 401


def test_refresh_rota_el_token(client):
    registrar(client)
    t1 = client.post("/auth/login", json={"usuario": "ana@example.com", "contrasena": "secreta123"}).json()
    r = client.post("/auth/refresh", json={"refresh_token": t1["refresh_token"]})
    assert r.status_code == 200
    t2 = r.json()
    assert t2["refresh_token"] != t1["refresh_token"]
    # El token viejo ya no sirve
    assert client.post("/auth/refresh", json={"refresh_token": t1["refresh_token"]}).status_code == 401


def test_logout(client):
    registrar(client)
    t = client.post("/auth/login", json={"usuario": "ana@example.com", "contrasena": "secreta123"}).json()
    assert client.post("/auth/logout", json={"refresh_token": t["refresh_token"]}).status_code == 204
    assert client.post("/auth/refresh", json={"refresh_token": t["refresh_token"]}).status_code == 401
