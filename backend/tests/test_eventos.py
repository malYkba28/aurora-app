from datetime import date

from app import eventos
from app.eventos import evento_activo, fin_del_evento

from .test_juegos import partida
from .util import usuario_con_sesion


def test_fechas_de_eventos():
    assert evento_activo(date(2026, 12, 23)) == "fin_de_ano"
    assert evento_activo(date(2027, 1, 6)) == "fin_de_ano"
    assert evento_activo(date(2027, 1, 7)) is None
    assert evento_activo(date(2027, 2, 14)) == "amor_amistad"
    assert evento_activo(date(2027, 10, 10)) == "salud_mental"
    assert evento_activo(date(2027, 11, 2)) == "dia_de_muertos"
    assert evento_activo(date(2027, 7, 1)) is None
    assert fin_del_evento("fin_de_ano", date(2026, 12, 23)) == date(2027, 1, 6)
    assert fin_del_evento("fin_de_ano", date(2027, 1, 2)) == date(2027, 1, 6)
    # sin eventos encimados en todo el año
    d = date(2027, 1, 1)
    while d.year == 2027:
        assert sum(eventos._dentro(d, e[1], e[2]) for e in eventos.EVENTOS.values()) <= 1
        d = date.fromordinal(d.toordinal() + 1)


def test_accesorio_de_temporada_solo_durante_su_evento(client, monkeypatch):
    monkeypatch.setattr(eventos, "hoy_local", lambda: date(2027, 7, 1))
    h = usuario_con_sesion(client)
    client.put("/avatar", headers=h, json={"tipo_base": "animal", "configuracion": {"color": "#FFD36E"}})
    for _ in range(3):
        partida(client, h, "respiracion", 600)  # 35 Soles
    assert client.get("/eventos/actual", headers=h).json() is None
    t = client.get("/tienda", headers=h).json()
    assert t["evento"] is None and not any(c["evento"] for c in t["cosmeticos"])
    assert client.post("/tienda/corazon/comprar", headers=h).status_code == 409

    monkeypatch.setattr(eventos, "hoy_local", lambda: date(2027, 2, 12))
    ev = client.get("/eventos/actual", headers=h).json()
    assert ev["codigo"] == "amor_amistad" and ev["termina"] == "2027-02-16" and ev["accesorio"] == "corazon"
    t = client.get("/tienda", headers=h).json()
    corazon = t["cosmeticos"][0]  # el del evento va primero
    assert corazon["codigo"] == "corazon" and corazon["evento"] == "Día del Amor y la Amistad" and corazon["disponible_hasta"] == "2027-02-16"
    assert not any(c["codigo"] == "gorro_festivo" for c in t["cosmeticos"])
    t = client.post("/tienda/corazon/comprar", headers=h).json()
    assert t["soles"] == 5
    client.put("/tienda/equipar", headers=h, json={"cosmeticos": ["corazon"]})

    # pasado el evento lo conserva y lo puede seguir usando
    monkeypatch.setattr(eventos, "hoy_local", lambda: date(2027, 3, 1))
    t = client.get("/tienda", headers=h).json()
    corazon = next(c for c in t["cosmeticos"] if c["codigo"] == "corazon")
    assert corazon["tengo"] and corazon["equipado"] and corazon["disponible_hasta"] is None
    assert client.put("/tienda/equipar", headers=h, json={"cosmeticos": ["corazon"]}).status_code == 200
