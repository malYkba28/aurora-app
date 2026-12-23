from datetime import timedelta

import pytest

from app.db import get_db
from app.main import app
from app.models import Gratitud, Partida, RegistroAnimo, UsoDiario
from app.security import ahora_utc

from .util import usuario_con_sesion


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


def partida(client, h, juego, segundos=120):
    return client.post("/juegos/partidas", headers=h, json={"juego": juego, "segundos": segundos})


def test_partida_da_soles_y_logro(client):
    h = usuario_con_sesion(client)
    e = client.get("/juegos/estado", headers=h).json()
    assert e["soles"] == 0 and e["minutos_restantes"] == 30 and len(e["juegos"]) == 7
    r = partida(client, h, "burbujas", 125).json()  # 3 minutos
    assert r["soles_ganados"] == 3 and r["minutos_usados"] == 3
    assert [l["codigo"] for l in r["logros_nuevos"]] == ["primera_partida"]
    assert r["soles"] == 3 + 5  # partida + premio del logro
    assert partida(client, h, "burbujas").json()["logros_nuevos"] == []
    assert partida(client, h, "ajedrez").status_code == 422


def test_limite_de_30_minutos_sin_contar_respiracion(client, db):
    h = usuario_con_sesion(client)
    assert partida(client, h, "memorama", 29 * 60).json()["minutos_restantes"] == 1
    r = partida(client, h, "mandalas", 600).json()  # solo cuenta el minuto que quedaba
    assert r["minutos_restantes"] == 0 and r["soles_ganados"] == 1
    bloqueado = partida(client, h, "burbujas")
    assert bloqueado.status_code == 409 and "respiración" in bloqueado.json()["detail"]
    ok = partida(client, h, "respiracion", 60).json()
    assert ok["minutos_usados"] == 30 and [l["codigo"] for l in ok["logros_nuevos"]] == ["primera_respiracion"]


def test_tope_diario_de_soles_por_juego(client):
    h = usuario_con_sesion(client)
    ganados = [partida(client, h, "respiracion", 600).json()["soles_ganados"] for _ in range(7)]
    assert ganados == [10, 10, 10, 10, 10, 0, 0]


def test_logros_por_animo_contactos_y_jardin(client, db):
    h = usuario_con_sesion(client)
    client.post("/animo", headers=h, json={"valor": 4})
    uid = db.query(RegistroAnimo).first().usuario_id
    for d in range(1, 7):  # 6 días anteriores
        db.add(RegistroAnimo(usuario_id=uid, valor=3, creado_en=ahora_utc() - timedelta(days=d)))
    db.commit()
    client.post("/contactos", headers=h, json={"nombre": "Diana", "telefono": "3271000000"})
    logros = {l["codigo"]: l["obtenido"] for l in client.get("/logros", headers=h).json()}
    assert logros["primer_animo"] and logros["animo_7_dias"] and logros["red_de_apoyo"]
    assert not logros["animo_30_dias"]
    e = client.get("/juegos/estado", headers=h).json()
    assert e["soles"] == 5 + 20 + 10 and e["nivel_jardin"] == 7 // 3


def test_tienda_comprar_equipar_y_conservar_al_editar_avatar(client, db):
    h = usuario_con_sesion(client)
    client.put("/avatar", headers=h, json={"tipo_base": "animal", "configuracion": {"color": "#FFD36E"}})
    t = client.get("/tienda", headers=h).json()
    assert t["soles"] == 0 and any(c["codigo"] == "halo_rayito" and c["precio_soles"] is None for c in t["cosmeticos"])
    assert client.post("/tienda/mono/comprar", headers=h).status_code == 409  # sin Soles
    assert client.post("/tienda/halo_rayito/comprar", headers=h).status_code == 409  # solo por logro
    for _ in range(3):
        partida(client, h, "respiracion", 600)  # 30 + 5 del logro
    t = client.post("/tienda/mono/comprar", headers=h).json()
    assert t["soles"] == 15 and next(c for c in t["cosmeticos"] if c["codigo"] == "mono")["tengo"]
    assert client.post("/tienda/mono/comprar", headers=h).status_code == 409
    assert client.put("/tienda/equipar", headers=h, json={"cosmeticos": ["bufanda"]}).status_code == 409
    t = client.put("/tienda/equipar", headers=h, json={"cosmeticos": ["mono"]}).json()
    assert next(c for c in t["cosmeticos"] if c["codigo"] == "mono")["equipado"]
    client.put("/avatar", headers=h, json={"tipo_base": "emoji", "configuracion": {"color": "#B8A9E0", "cosmeticos": ["x"]}})
    assert client.get("/avatar", headers=h).json()["configuracion"] == {"color": "#B8A9E0", "cosmeticos": ["mono"]}
    movs = client.get("/soles/movimientos", headers=h).json()
    assert movs[0]["cantidad"] == -20 and movs[0]["referencia"] == "mono"


def test_frasco_de_gratitud_cifrado(client, db):
    h = usuario_con_sesion(client)
    g = client.post("/gratitud", headers=h, json={"texto": "  Mi familia   y mi perro "}).json()
    assert g["texto"] == "Mi familia y mi perro"
    assert b"perro" not in db.query(Gratitud).one().texto
    assert client.post("/gratitud", headers=h, json={"texto": ""}).status_code == 422
    otro = usuario_con_sesion(client, correo="otro@x.mx")
    assert client.get("/gratitud", headers=otro).json() == []
    assert client.delete(f"/gratitud/{g['id']}", headers=otro).status_code == 404
    assert client.delete(f"/gratitud/{g['id']}", headers=h).status_code == 204
    for i in range(10):
        client.post("/gratitud", headers=h, json={"texto": f"cosa {i}"})
    assert {l["codigo"]: l["obtenido"] for l in client.get("/logros", headers=h).json()}["gratitud_10"]


def test_borrar_cuenta_borra_soles_y_juegos(client, db):
    h = usuario_con_sesion(client)
    partida(client, h, "burbujas")
    client.request("DELETE", "/cuenta", headers=h, json={"contrasena": "secreta123", "confirmacion": "BORRAR"})
    assert db.query(Partida).count() == 0 and db.query(UsoDiario).count() == 0
