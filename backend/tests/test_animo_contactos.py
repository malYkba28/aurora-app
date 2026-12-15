from app.cifrado import cifrar, descifrar
from tests.util import usuario_con_sesion


def test_cifrado_ida_y_vuelta():
    dato = cifrar("Hoy me sentí raro")
    assert b"raro" not in dato
    assert descifrar(dato) == "Hoy me sentí raro"
    assert cifrar("x") != cifrar("x")  # cada vez usa un nonce distinto


def test_animo_registrar_y_consultar(client):
    h = usuario_con_sesion(client)
    r = client.post("/animo", json={"valor": 2, "nota": "Día pesado"}, headers=h)
    assert r.status_code == 201
    assert r.json()["etiqueta"] == "mal" and r.json()["nota"] == "Día pesado"
    client.post("/animo", json={"valor": 4}, headers=h)
    hist = client.get("/animo", headers=h).json()
    assert [x["valor"] for x in hist] == [4, 2]
    res = client.get("/animo/resumen", headers=h).json()
    assert res["registros"] == 2 and res["promedio"] == 3.0 and res["ultimo"]["valor"] == 4


def test_animo_valor_invalido_y_sin_sesion(client):
    h = usuario_con_sesion(client)
    assert client.post("/animo", json={"valor": 7}, headers=h).status_code == 422
    assert client.post("/animo", json={"valor": 0}, headers=h).status_code == 422
    assert client.post("/animo", json={"valor": 3}).status_code == 401


def test_animo_es_privado(client):
    h1 = usuario_con_sesion(client, "a@x.com")
    h2 = usuario_con_sesion(client, "b@x.com")
    client.post("/animo", json={"valor": 1, "nota": "secreto"}, headers=h1)
    assert client.get("/animo", headers=h2).json() == []


def test_contactos_crud(client):
    h = usuario_con_sesion(client)
    r = client.post("/contactos", json={"nombre": "Mamá", "telefono": "327 105 0000", "parentesco": "madre"},
                    headers=h)
    assert r.status_code == 201
    c = r.json()
    assert c["telefono"] == "3271050000"
    r = client.put(f"/contactos/{c['id']}", json={"nombre": "Mamá Rosa", "telefono": "3271050001"}, headers=h)
    assert r.json()["nombre"] == "Mamá Rosa"
    assert len(client.get("/contactos", headers=h).json()) == 1
    assert client.delete(f"/contactos/{c['id']}", headers=h).status_code == 204
    assert client.get("/contactos", headers=h).json() == []


def test_contactos_maximo_y_ajenos(client):
    h1 = usuario_con_sesion(client, "a@x.com")
    h2 = usuario_con_sesion(client, "b@x.com")
    ids = [client.post("/contactos", json={"nombre": f"Persona {i}", "telefono": f"327105000{i}"}, headers=h1)
           .json()["id"] for i in range(5)]
    assert client.post("/contactos", json={"nombre": "Sexta", "telefono": "3271050009"}, headers=h1).status_code == 409
    # Otro usuario no puede ver, editar ni borrar contactos ajenos
    assert client.get("/contactos", headers=h2).json() == []
    assert client.delete(f"/contactos/{ids[0]}", headers=h2).status_code == 404
    assert client.put(f"/contactos/{ids[0]}", json={"nombre": "X Y", "telefono": "3271050000"},
                      headers=h2).status_code == 404


def test_contacto_telefono_invalido(client):
    h = usuario_con_sesion(client)
    assert client.post("/contactos", json={"nombre": "Mamá", "telefono": "123"}, headers=h).status_code == 422
