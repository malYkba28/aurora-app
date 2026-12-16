from datetime import timedelta

import pytest

from app.db import get_db
from app.main import app
from app.models import Cita, NotaSesion, RelacionPaciente
from app.security import ahora_utc

from .test_psicologos import psicologo_aprobado
from .util import usuario_con_sesion


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


@pytest.fixture()
def escenario(client, db):
    """Psicóloga aprobada con horario todos los días 9-13 y un paciente."""
    hp, pid = psicologo_aprobado(client, db, correo="psi@x.mx")
    client.put("/psicologos/yo/disponibilidad", headers=hp,
               json=[{"dia_semana": d, "hora_inicio": "09:00", "hora_fin": "13:00"} for d in range(7)])
    hu = usuario_con_sesion(client, correo="paciente@x.mx")
    libres = client.get(f"/psicologos/{pid}/horarios?dias=7", headers=hu).json()
    return hp, pid, hu, libres


def agendar(client, h, pid, inicio, modalidad="videollamada"):
    return client.post("/citas", headers=h, json={"psicologo_id": pid, "inicio": inicio, "modalidad": modalidad})


def al_pasado(db, cita_id, horas=1):
    c = db.get(Cita, cita_id)
    dur = c.fin - c.inicio
    c.inicio = ahora_utc() - timedelta(hours=horas)
    c.fin = c.inicio + dur
    db.commit()


def test_agendar_y_ver_en_las_dos_agendas(client, escenario):
    hp, pid, hu, libres = escenario
    r = agendar(client, hu, pid, libres[0]["inicio"])
    assert r.status_code == 201, r.text
    c = r.json()
    assert c["estado"] == "agendada" and c["relacion_estado"] == "pendiente" and c["pago_estado"] == "sin_pago"
    assert c["precio_mxn"] == 500 and c["paciente_nombre"] == "Ana López"
    # el horario ya no aparece libre y no se puede volver a tomar
    assert libres[0]["inicio"] not in [x["inicio"] for x in client.get(f"/psicologos/{pid}/horarios?dias=7",
                                                                        headers=hu).json()]
    otro = usuario_con_sesion(client, correo="otro@x.mx")
    assert agendar(client, otro, pid, libres[0]["inicio"]).status_code == 409
    assert [x["id"] for x in client.get("/citas", headers=hu).json()] == [c["id"]]
    assert [x["id"] for x in client.get("/citas?como=psicologo", headers=hp).json()] == [c["id"]]
    assert client.get("/citas?como=psicologo", headers=hu).json() == []


def test_reglas_al_agendar(client, escenario):
    hp, pid, hu, libres = escenario
    assert agendar(client, hp, pid, libres[0]["inicio"]).status_code == 409  # consigo misma
    assert agendar(client, hu, pid, "2030-01-01T03:17:00").status_code == 409  # fuera de horario
    assert agendar(client, hu, 999, libres[0]["inicio"]).status_code == 404
    for x in libres[:3]:
        assert agendar(client, hu, pid, x["inicio"]).status_code == 201
    assert agendar(client, hu, pid, libres[3]["inicio"]).status_code == 409  # máximo 3 próximas


def test_presencial_solo_si_lo_ofrece(client, db):
    hp, pid = psicologo_aprobado(client, db, correo="psi@x.mx", modalidad="videollamada", direccion_consultorio=None)
    client.put("/psicologos/yo/disponibilidad", headers=hp,
               json=[{"dia_semana": d, "hora_inicio": "09:00", "hora_fin": "13:00"} for d in range(7)])
    hu = usuario_con_sesion(client, correo="p@x.mx")
    libre = client.get(f"/psicologos/{pid}/horarios", headers=hu).json()[0]["inicio"]
    assert agendar(client, hu, pid, libre, "presencial").status_code == 409


def test_cancelar_con_y_sin_reembolso(client, db, escenario):
    hp, pid, hu, libres = escenario
    c1 = agendar(client, hu, pid, libres[0]["inicio"]).json()
    r = client.post(f"/citas/{c1['id']}/cancelar", headers=hu)
    assert r.json()["cita"]["cancelada_por"] == "usuario" and "devolvemos" in r.json()["mensaje"]
    assert client.post(f"/citas/{c1['id']}/cancelar", headers=hu).status_code == 409
    c2 = agendar(client, hu, pid, libres[1]["inicio"]).json()
    cita = db.get(Cita, c2["id"])
    cita.inicio = ahora_utc() + timedelta(minutes=30)
    cita.pago_estado = "pagado"
    db.commit()
    r = client.post(f"/citas/{c2['id']}/cancelar", headers=hu).json()
    assert "no hay reembolso" in r["mensaje"] and r["cita"]["pago_estado"] == "pagado"
    c3 = agendar(client, hu, pid, libres[2]["inicio"]).json()
    r = client.post(f"/citas/{c3['id']}/cancelar", headers=hp).json()
    assert r["cita"]["cancelada_por"] == "psicologo"
    ajeno = usuario_con_sesion(client, correo="ajeno@x.mx")
    assert client.post(f"/citas/{c3['id']}/cancelar", headers=ajeno).status_code == 404


def test_reprogramar(client, escenario):
    hp, pid, hu, libres = escenario
    c = agendar(client, hu, pid, libres[0]["inicio"]).json()
    assert client.post(f"/citas/{c['id']}/reprogramar", headers=hp,
                       json={"inicio": libres[1]["inicio"]}).status_code == 403
    r = client.post(f"/citas/{c['id']}/reprogramar", headers=hu, json={"inicio": libres[1]["inicio"]})
    assert r.status_code == 200 and r.json()["inicio"].startswith(libres[1]["inicio"][:16])
    # se puede volver a su horario original y el anterior queda libre
    assert client.post(f"/citas/{c['id']}/reprogramar", headers=hu,
                       json={"inicio": libres[0]["inicio"]}).status_code == 200


def test_cerrar_calificar_y_nota(client, db, escenario):
    hp, pid, hu, libres = escenario
    c = agendar(client, hu, pid, libres[0]["inicio"]).json()
    assert client.post(f"/citas/{c['id']}/cerrar", headers=hp, json={"resultado": "completada"}).status_code == 409
    assert client.post(f"/citas/{c['id']}/calificar", headers=hu, json={"estrellas": 5}).status_code == 409
    al_pasado(db, c["id"])
    assert client.post(f"/citas/{c['id']}/cerrar", headers=hu, json={"resultado": "completada"}).status_code == 403
    r = client.post(f"/citas/{c['id']}/cerrar", headers=hp, json={"resultado": "completada"}).json()
    assert r["estado"] == "completada" and r["relacion_estado"] == "activa"
    assert client.post(f"/citas/{c['id']}/calificar", headers=hu, json={"estrellas": 6}).status_code == 422
    assert client.post(f"/citas/{c['id']}/calificar", headers=hu,
                       json={"estrellas": 4, "comentario": " Muy amable "}).json()["calificada"] is True
    assert client.post(f"/citas/{c['id']}/calificar", headers=hu, json={"estrellas": 1}).status_code == 409
    perfil = client.get(f"/psicologos/{pid}", headers=hu).json()
    assert perfil["calificacion"] == 4.0 and perfil["resenas"][0]["comentario"] == "Muy amable"

    assert client.put(f"/citas/{c['id']}/nota", headers=hu, json={"texto": "x"}).status_code == 404
    assert client.get(f"/citas/{c['id']}/nota", headers=hp).json() == {"texto": None}
    client.put(f"/citas/{c['id']}/nota", headers=hp, json={"texto": "Avance con la ansiedad"})
    assert client.get(f"/citas/{c['id']}/nota", headers=hp).json()["texto"] == "Avance con la ansiedad"
    assert b"ansiedad" not in db.query(NotaSesion).one().texto


def test_rechazar_paciente_cancela_sus_citas_y_no_lo_deja_agendar(client, db, escenario):
    hp, pid, hu, libres = escenario
    agendar(client, hu, pid, libres[0]["inicio"])
    pacientes = client.get("/psicologos/yo/pacientes", headers=hp).json()
    assert pacientes[0]["estado"] == "pendiente" and pacientes[0]["proxima_cita"] is not None
    rid = pacientes[0]["relacion_id"]
    url = f"/psicologos/yo/pacientes/{rid}/respuesta"
    assert client.post(url, headers=hp, json={"aceptar": False}).status_code == 422
    assert client.post(url, headers=hp, json={"aceptar": False, "razon": "otra"}).status_code == 422
    r = client.post(url, headers=hp, json={"aceptar": False, "razon": "agenda_llena"})
    assert r.json()["estado"] == "rechazada"
    cita = client.get("/citas", headers=hu).json()[0]
    assert cita["estado"] == "cancelada" and cita["motivo_rechazo"] == "agenda_llena"
    assert agendar(client, hu, pid, libres[1]["inicio"]).status_code == 409
    assert client.post(url, headers=hp, json={"aceptar": True}).status_code == 409


def test_permiso_de_animo_y_alertas_en_el_panel(client, db, escenario):
    hp, pid, hu, libres = escenario
    agendar(client, hu, pid, libres[0]["inicio"])
    rid = client.get("/psicologos/yo/pacientes", headers=hp).json()[0]["relacion_id"]
    client.post(f"/psicologos/yo/pacientes/{rid}/respuesta", headers=hp, json={"aceptar": True})
    client.post("/animo", headers=hu, json={"valor": 2, "nota": "secreto"})
    assert client.get(f"/psicologos/yo/pacientes/{rid}/animo", headers=hp).status_code == 403
    assert client.put(f"/psicologos/{pid}/permisos", headers=hu, json={"animo": True}).json() == {"animo": True}
    animo = client.get(f"/psicologos/yo/pacientes/{rid}/animo", headers=hp).json()
    assert animo[0]["valor"] == 2 and "nota" not in animo[0]
    client.put(f"/psicologos/{pid}/permisos", headers=hu, json={"animo": False})
    assert client.get(f"/psicologos/yo/pacientes/{rid}/animo", headers=hp).status_code == 403

    assert client.get("/psicologos/yo/alertas", headers=hp).json() == []
    client.post("/emergencia", headers=hu, json={"confirmado": True})
    alertas = client.get("/psicologos/yo/alertas", headers=hp).json()
    assert len(alertas) == 1 and alertas[0]["paciente"] == "Ana López" and alertas[0]["nivel"] == "muy_alto"
    # un usuario normal no entra al panel
    assert client.get("/psicologos/yo/alertas", headers=hu).status_code == 404


def test_borrar_cuenta_del_paciente_borra_sus_citas(client, db, escenario):
    hp, pid, hu, libres = escenario
    agendar(client, hu, pid, libres[0]["inicio"])
    client.request("DELETE", "/cuenta", headers=hu, json={"contrasena": "secreta123", "confirmacion": "BORRAR"})
    assert db.query(Cita).count() == 0 and db.query(RelacionPaciente).count() == 0
