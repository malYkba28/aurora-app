from datetime import timedelta

import pytest

from app.db import get_db
from app.main import app
from app.models import RelacionPaciente, Usuario
from app.security import ahora_utc

from .test_psicologos import psicologo_aprobado
from .util import usuario_con_sesion


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


def admin_h(client):
    tok = client.post("/auth/login", json={"usuario": "admin@x.mx", "contrasena": "secreta123"}).json()["access_token"]
    return {"Authorization": f"Bearer {tok}"}


def relaciones(db, pid, rechazadas, activas, dias=0, razon="agenda_llena"):
    for i in range(rechazadas + activas):
        u = Usuario(nombre=f"P{pid}-{i}-{dias}", correo=f"p{pid}_{i}_{dias}_{razon}@x.mx", contrasena_hash="x",
                    fecha_nacimiento=ahora_utc().date().replace(year=1990))
        db.add(u)
        db.flush()
        rech = i < rechazadas
        db.add(RelacionPaciente(usuario_id=u.id, psicologo_id=pid, estado="rechazada" if rech else "activa",
                                razon_rechazo=razon if rech else None,
                                creado_en=ahora_utc() - timedelta(days=dias)))
    db.commit()


def test_sugerencias_para_quien_fue_rechazado(client, db):
    _, a = psicologo_aprobado(client, db, correo="a@x.mx", cedula="10000001")
    _, b = psicologo_aprobado(client, db, correo="b@x.mx", cedula="10000002", especialidad="Duelo")
    _, c = psicologo_aprobado(client, db, correo="c@x.mx", cedula="10000003")
    _, d = psicologo_aprobado(client, db, correo="d@x.mx", cedula="10000004")
    hu = usuario_con_sesion(client, correo="paciente@x.mx")
    uid = db.query(Usuario).filter(Usuario.correo == "paciente@x.mx").one().id
    db.add(RelacionPaciente(usuario_id=uid, psicologo_id=a, estado="rechazada", razon_rechazo="agenda_llena"))
    db.add(RelacionPaciente(usuario_id=uid, psicologo_id=d, estado="rechazada", razon_rechazo="otra"))
    db.commit()
    s = client.get(f"/psicologos/{a}/sugerencias", headers=hu).json()
    assert [x["id"] for x in s] == [c, b]  # primero la misma especialidad; sin los que lo rechazaron
    assert client.get("/psicologos/999/sugerencias", headers=hu).status_code == 404


def test_admin_ve_psicologos_que_rechazan_demasiado(client, db):
    _, a = psicologo_aprobado(client, db, correo="a@x.mx", cedula="10000005")
    _, b = psicologo_aprobado(client, db, correo="b@x.mx", cedula="10000006")
    _, c = psicologo_aprobado(client, db, correo="c@x.mx", cedula="10000007")
    relaciones(db, a, rechazadas=5, activas=3)  # 5 de 8: sí
    relaciones(db, a, rechazadas=1, activas=0, razon="conflicto_interes")
    relaciones(db, b, rechazadas=5, activas=6)  # menos de la mitad: no
    relaciones(db, c, rechazadas=6, activas=0, dias=120)  # hace más de 90 días: no
    hu = usuario_con_sesion(client, correo="x@x.mx")
    assert client.get("/admin/rechazos", headers=hu).status_code == 403
    r = client.get("/admin/rechazos", headers=admin_h(client)).json()
    assert len(r) == 1
    assert r[0]["psicologo_id"] == a and r[0]["correo"] == "a@x.mx"
    assert r[0]["rechazados"] == 6 and r[0]["pacientes_nuevos"] == 9
    assert r[0]["razones"] == {"agenda_llena": 5, "conflicto_interes": 1}
