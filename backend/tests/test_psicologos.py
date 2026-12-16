from datetime import date, datetime, time, timedelta
from zoneinfo import ZoneInfo

import pytest

from app.agenda import a_local, a_utc, horarios_libres
from app.db import get_db
from app.main import app
from app.models import Psicologo, Usuario
from app.security import ahora_utc

from .util import usuario_con_sesion

Z = ZoneInfo("America/Mazatlan")


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


PERFIL = {"cedula": "12345678", "especialidad": "Ansiedad y depresión", "descripcion": "Terapia breve",
          "precio_mxn": 500, "modalidad": "ambas", "direccion_consultorio": "Av. México 10, Tepic",
          "municipio": "Tepic", "duracion_cita_min": 50}


def hacer_admin(db, correo):
    u = db.query(Usuario).filter(Usuario.correo == correo).one()
    u.rol = "admin"
    db.commit()


def psicologo_aprobado(client, db, correo="psi@x.mx", **cambios):
    h = usuario_con_sesion(client, correo=correo, edad=35)
    r = client.post("/psicologos/solicitud", headers=h, json={**PERFIL, **cambios})
    assert r.status_code == 201, r.text
    if db.query(Usuario).filter(Usuario.rol == "admin").count() == 0:
        usuario_con_sesion(client, correo="admin@x.mx", edad=30)
        hacer_admin(db, "admin@x.mx")
    tok = client.post("/auth/login", json={"usuario": "admin@x.mx", "contrasena": "secreta123"}).json()["access_token"]
    d = client.post(f"/admin/psicologos/{r.json()['id']}/decision", headers={"Authorization": f"Bearer {tok}"},
                    json={"aprobar": True})
    assert d.status_code == 200, d.text
    return h, r.json()["id"]


# ---------- cálculo de horarios ----------

def test_conversion_de_zona():
    local = datetime(2027, 1, 4, 9, 0)
    assert a_utc(local, Z) == datetime(2027, 1, 4, 16, 0)  # Nayarit es UTC-7 todo el año
    assert a_local(datetime(2027, 1, 4, 16, 0), Z) == local


def test_horarios_libres_respeta_bloques_citas_bloqueos_y_anticipacion():
    lunes = date(2027, 1, 4)
    libres = horarios_libres(
        desde=lunes, dias=8,
        bloques=[(0, time(9), time(12)), (2, time(16), time(17))],  # lunes 9-12, miércoles 16-17
        bloqueos=[(date(2027, 1, 6), date(2027, 1, 6))],  # el miércoles bloqueado
        ocupadas_utc=[(a_utc(datetime(2027, 1, 4, 9, 50), Z), a_utc(datetime(2027, 1, 4, 10, 40), Z))],
        duracion_min=50, ahora_utc=a_utc(datetime(2027, 1, 4, 8, 0), Z), anticipacion=timedelta(hours=2), zona=Z)
    locales = [a_local(x, Z) for x in libres]
    # lunes 4: 9:00 (antes de 2 h), 9:50 ocupada, 10:40 sí, 11:30 no cabe (terminaría 12:20)
    assert locales == [datetime(2027, 1, 4, 10, 40), datetime(2027, 1, 11, 9, 0), datetime(2027, 1, 11, 9, 50),
                       datetime(2027, 1, 11, 10, 40)]


# ---------- solicitud y aprobación ----------

def test_solicitud_queda_pendiente_y_valida_datos(client):
    h = usuario_con_sesion(client, correo="psi@x.mx", edad=35)
    assert client.post("/psicologos/solicitud", headers=h, json={**PERFIL, "cedula": "12"}).status_code == 422
    assert client.post("/psicologos/solicitud", headers=h,
                       json={**PERFIL, "modalidad": "presencial", "direccion_consultorio": ""}).status_code == 422
    assert client.post("/psicologos/solicitud", headers=h, json={**PERFIL, "especialidad": "Magia"}).status_code == 422
    r = client.post("/psicologos/solicitud", headers=h, json=PERFIL)
    assert r.status_code == 201 and r.json()["estado"] == "pendiente"
    assert client.post("/psicologos/solicitud", headers=h, json=PERFIL).status_code == 409
    otro = usuario_con_sesion(client, correo="otro@x.mx", edad=40)
    assert client.post("/psicologos/solicitud", headers=otro, json=PERFIL).status_code == 409  # cédula repetida
    menor = usuario_con_sesion(client, correo="menor@x.mx", edad=17)
    assert client.post("/psicologos/solicitud", headers=menor, json={**PERFIL, "cedula": "7654321"}).status_code == 403
    # pendiente: no aparece en el directorio
    assert client.get("/psicologos", headers=otro).json() == []


def test_solo_el_admin_aprueba_y_el_rechazo_pide_motivo(client, db):
    h = usuario_con_sesion(client, correo="psi@x.mx", edad=35)
    pid = client.post("/psicologos/solicitud", headers=h, json=PERFIL).json()["id"]
    assert client.get("/admin/psicologos", headers=h).status_code == 403
    usuario_con_sesion(client, correo="admin@x.mx", edad=30)
    hacer_admin(db, "admin@x.mx")
    tok = client.post("/auth/login", json={"usuario": "admin@x.mx", "contrasena": "secreta123"}).json()["access_token"]
    ha = {"Authorization": f"Bearer {tok}"}
    pend = client.get("/admin/psicologos", headers=ha).json()
    assert [p["id"] for p in pend] == [pid] and pend[0]["correo"] == "psi@x.mx"
    assert client.post(f"/admin/psicologos/{pid}/decision", headers=ha, json={"aprobar": False}).status_code == 422
    r = client.post(f"/admin/psicologos/{pid}/decision", headers=ha, json={"aprobar": False, "motivo": "Cédula no coincide"})
    assert r.json()["estado"] == "rechazado"
    yo = client.get("/psicologos/yo", headers=h).json()
    assert yo["motivo_rechazo"] == "Cédula no coincide"
    # corrige y vuelve a revisión
    assert client.put("/psicologos/yo", headers=h, json={**PERFIL, "cedula": "1234567"}).json()["estado"] == "pendiente"
    client.post(f"/admin/psicologos/{pid}/decision", headers=ha, json={"aprobar": True})
    assert db.query(Usuario).filter(Usuario.correo == "psi@x.mx").one().rol == "psicologo"
    # aprobado: ya no puede cambiar la cédula solo
    assert client.put("/psicologos/yo", headers=h, json={**PERFIL, "cedula": "1111111"}).status_code == 409


# ---------- disponibilidad, directorio y horarios ----------

def test_disponibilidad_y_bloqueos(client, db):
    h, _ = psicologo_aprobado(client, db)
    encimados = [{"dia_semana": 0, "hora_inicio": "09:00", "hora_fin": "12:00"},
                 {"dia_semana": 0, "hora_inicio": "11:00", "hora_fin": "13:00"}]
    assert client.put("/psicologos/yo/disponibilidad", headers=h, json=encimados).status_code == 422
    assert client.put("/psicologos/yo/disponibilidad", headers=h,
                      json=[{"dia_semana": 1, "hora_inicio": "10:00", "hora_fin": "09:00"}]).status_code == 422
    ok = client.put("/psicologos/yo/disponibilidad", headers=h, json=[
        {"dia_semana": 2, "hora_inicio": "16:00", "hora_fin": "18:00"},
        {"dia_semana": 0, "hora_inicio": "09:00", "hora_fin": "12:00"}])
    assert [b["dia_semana"] for b in ok.json()] == [0, 2]
    assert len(client.get("/psicologos/yo/disponibilidad", headers=h).json()) == 2
    b = client.post("/psicologos/yo/bloqueos", headers=h, json={"fecha_inicio": "2027-01-10", "fecha_fin": "2027-01-12",
                                                               "motivo": "Vacaciones"}).json()
    assert client.get("/psicologos/yo/bloqueos", headers=h).json()[0]["motivo"] == "Vacaciones"
    assert client.delete(f"/psicologos/yo/bloqueos/{b['id']}", headers=h).status_code == 204
    assert client.get("/psicologos/yo/bloqueos", headers=h).json() == []


def test_directorio_filtros_y_horarios(client, db):
    h1, p1 = psicologo_aprobado(client, db, correo="a@x.mx", precio_mxn=400, modalidad="videollamada",
                                direccion_consultorio=None)
    h2, p2 = psicologo_aprobado(client, db, correo="b@x.mx", cedula="87654321", precio_mxn=800,
                                especialidad="Duelo")
    u = usuario_con_sesion(client, correo="paciente@x.mx")
    todos = client.get("/psicologos", headers=u).json()
    assert {t["id"] for t in todos} == {p1, p2}
    assert [t["id"] for t in client.get("/psicologos?modalidad=presencial", headers=u).json()] == [p2]
    assert [t["id"] for t in client.get("/psicologos?precio_max=500", headers=u).json()] == [p1]
    assert [t["id"] for t in client.get("/psicologos?especialidad=Duelo", headers=u).json()] == [p2]
    assert [t["id"] for t in client.get("/psicologos?orden=precio", headers=u).json()] == [p1, p2]
    # un psicólogo no se ve a sí mismo en el directorio
    assert [t["id"] for t in client.get("/psicologos", headers=h1).json()] == [p2]

    client.put("/psicologos/yo/disponibilidad", headers=h1,
               json=[{"dia_semana": d, "hora_inicio": "09:00", "hora_fin": "11:00"} for d in range(7)])
    perfil = client.get(f"/psicologos/{p1}", headers=u).json()
    assert perfil["direccion_consultorio"] is None and len(perfil["horario_semanal"]) == 7
    manana = (a_local(ahora_utc(), Z).date() + timedelta(days=1)).isoformat()
    libres = client.get(f"/psicologos/{p1}/horarios?desde={manana}&dias=2", headers=u).json()
    assert [x["inicio_local"][11:16] for x in libres] == ["09:00", "09:50", "09:00", "09:50"]
    assert client.get(f"/psicologos/{p1}/horarios?dias=40", headers=u).status_code == 422
    assert client.get("/psicologos/9999", headers=u).status_code == 404
