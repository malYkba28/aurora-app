import json

from app.db import get_db
from app.main import app
from app.models import BitacoraAcceso

from .test_citas import agendar
from .test_psicologos import psicologo_aprobado
from .util import usuario_con_sesion


def test_mis_datos_trae_todo_descifrado_y_queda_en_bitacora(client):
    hp, pid = psicologo_aprobado(client, next(app.dependency_overrides[get_db]()), correo="psi@x.mx")
    client.put("/psicologos/yo/disponibilidad", headers=hp,
               json=[{"dia_semana": d, "hora_inicio": "09:00", "hora_fin": "13:00"} for d in range(7)])
    h = usuario_con_sesion(client, correo="ana@x.mx")
    client.post("/animo", headers=h, json={"valor": 4, "nota": "buen día"})
    client.post("/contactos", headers=h, json={"nombre": "Mamá", "telefono": "3111234567", "relacion": "madre"})
    conv = client.post("/chat/conversaciones", headers=h).json()["id"]
    client.post(f"/chat/conversaciones/{conv}/mensajes", headers=h, json={"texto": "hola Rayito"})
    client.post("/gratitud", headers=h, json={"texto": "mi perro"})
    client.post("/soporte", headers=h, json={"tema": "app", "mensaje": "una duda"})
    libre = client.get(f"/psicologos/{pid}/horarios?dias=7", headers=h).json()[0]["inicio"]
    assert agendar(client, h, pid, libre).status_code == 201

    r = client.get("/cuenta/mis-datos", headers=h)
    assert r.status_code == 200
    d = r.json()
    texto = json.dumps(d, ensure_ascii=False)
    assert "contrasena_hash" not in texto
    assert d["cuenta"]["correo"] == "ana@x.mx"
    assert d["animo"][0]["nota"] == "buen día"  # descifrado
    assert d["contactos_de_confianza"][0]["nombre"] == "Mamá"
    assert d["conversaciones_con_rayito"][0]["mensajes"][0]["contenido"] == "hola Rayito"
    assert d["gratitud"][0]["texto"] == "mi perro"
    assert d["soporte"][0]["mensaje"] == "una duda"
    assert len(d["citas"]) == 1 and d["psicologos"][0]["estado"] == "pendiente"
    assert d["perfil_de_psicologo"] is None
    # la consulta queda registrada y aparece en la siguiente descarga
    db = next(app.dependency_overrides[get_db]())
    assert db.query(BitacoraAcceso).filter(BitacoraAcceso.accion == "exportar").count() == 1
    d2 = client.get("/cuenta/mis-datos", headers=h).json()
    assert any(a["accion"] == "exportar" and a["quien"] == "tú" for a in d2["quien_vio_tus_datos"])
    # el psicólogo ve su perfil profesional en sus datos, pero no los de la paciente
    dp = client.get("/cuenta/mis-datos", headers=hp).json()
    assert dp["perfil_de_psicologo"]["cedula"] == "12345678"
    assert "hola Rayito" not in json.dumps(dp, ensure_ascii=False)
