import pytest

from app.db import get_db
from app.main import app
from app.models import MensajePsicologo, Notificacion
from app.moderacion import revisar

from .test_citas import agendar, al_pasado
from .test_psicologos import hacer_admin, psicologo_aprobado
from .util import usuario_con_sesion


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


@pytest.fixture()
def pareja(client, db):
    """Psicóloga y paciente con relación activa (cita realizada)."""
    hp, pid = psicologo_aprobado(client, db, correo="psi@x.mx")
    client.put("/psicologos/yo/disponibilidad", headers=hp,
               json=[{"dia_semana": d, "hora_inicio": "09:00", "hora_fin": "13:00"} for d in range(7)])
    hu = usuario_con_sesion(client, correo="paciente@x.mx")
    libre = client.get(f"/psicologos/{pid}/horarios?dias=7", headers=hu).json()[0]["inicio"]
    c = agendar(client, hu, pid, libre).json()
    al_pasado(db, c["id"])
    client.post(f"/citas/{c['id']}/cerrar", headers=hp, json={"resultado": "completada"})
    rid = client.get("/chats-psicologo", headers=hu).json()[0]["relacion_id"]
    return hp, hu, rid


def test_moderacion():
    assert revisar("Hola, ¿cómo te fue con el ejercicio?") is None
    assert revisar("mándame mensaje al 327 105 2201") == "datos de contacto fuera de la app"
    assert revisar("mi correo es ana@gmail.com") == "datos de contacto fuera de la app"
    assert revisar("búscame en Instagram") == "datos de contacto fuera de la app"
    assert revisar("mejor hazme una transferencia") == "pago fuera de la app"
    assert revisar("eres un idiota") == "lenguaje ofensivo"
    assert revisar("mándame fotos íntimas") == "contenido sexual o romántico"


def test_chat_solo_si_ambos_aceptan(client, pareja):
    hp, hu, rid = pareja
    url = f"/chats-psicologo/{rid}/mensajes"
    assert client.post(url, headers=hu, json={"texto": "Hola"}).status_code == 409
    c = client.put(f"/chats-psicologo/{rid}/aceptar", headers=hu, json={"acepto": True}).json()
    assert c["yo_acepte"] and not c["otro_acepto"] and not c["activo"]
    assert client.post(url, headers=hu, json={"texto": "Hola"}).status_code == 409
    vista_psi = client.get("/chats-psicologo", headers=hp).json()[0]
    assert vista_psi["papel"] == "psicologo" and vista_psi["otro_acepto"] and vista_psi["con"] == "Ana López"
    assert client.put(f"/chats-psicologo/{rid}/aceptar", headers=hp, json={"acepto": True}).json()["activo"]

    assert client.post(url, headers=hu, json={"texto": "  Hola doctora  "}).json()["texto"] == "Hola doctora"
    assert client.get("/chats-psicologo", headers=hp).json()[0]["sin_leer"] == 1
    msgs = client.get(url, headers=hp).json()
    assert [(m["mio"], m["texto"]) for m in msgs] == [(False, "Hola doctora")]
    assert client.get("/chats-psicologo", headers=hp).json()[0]["sin_leer"] == 0  # ya leído
    client.post(url, headers=hp, json={"texto": "Hola, ¿cómo estás?"})
    assert [m["mio"] for m in client.get(url, headers=hu).json()] == [True, False]
    # un extraño no entra
    otro = usuario_con_sesion(client, correo="otro@x.mx")
    assert client.get(url, headers=otro).status_code == 404
    # cualquiera lo puede cerrar
    client.put(f"/chats-psicologo/{rid}/aceptar", headers=hp, json={"acepto": False})
    assert client.post(url, headers=hu, json={"texto": "¿Sigues?"}).status_code == 409


def test_mensajes_cifrados_y_marcados_solo_los_problematicos_llegan_al_admin(client, db, pareja):
    hp, hu, rid = pareja
    for h in (hu, hp):
        client.put(f"/chats-psicologo/{rid}/aceptar", headers=h, json={"acepto": True})
    url = f"/chats-psicologo/{rid}/mensajes"
    client.post(url, headers=hu, json={"texto": "Me siento mejor esta semana"})
    client.post(url, headers=hp, json={"texto": "Mejor deposítame por fuera, es más barato"})
    assert all(b"semana" not in m.texto for m in db.query(MensajePsicologo).all())
    hacer_admin(db, "psi@x.mx")  # el psicólogo de prueba hace de admin para no crear otra cuenta
    tok = client.post("/auth/login", json={"usuario": "psi@x.mx", "contrasena": "secreta123"}).json()["access_token"]
    ha = {"Authorization": f"Bearer {tok}"}
    marcados = client.get("/admin/mensajes-marcados", headers=ha).json()
    assert len(marcados) == 1 and marcados[0]["motivo"] == "pago fuera de la app"
    assert client.get("/admin/mensajes-marcados", headers=hu).status_code == 403
    client.post(f"/admin/mensajes-marcados/{marcados[0]['id']}/revisado", headers=ha)
    assert client.get("/admin/mensajes-marcados", headers=ha).json() == []


def test_psicologo_lee_chats_con_rayito_solo_con_permiso(client, pareja, ia):
    hp, hu, rid = pareja
    c = client.post("/chat/conversaciones", headers=hu).json()["id"]
    client.post(f"/chat/conversaciones/{c}/mensajes", headers=hu, json={"texto": "Hoy fue un día difícil"})
    url = f"/chats-psicologo/{rid}/rayito"
    assert client.get(url, headers=hp).status_code == 403
    assert client.put(f"/chats-psicologo/{rid}/permiso-rayito", headers=hp, json={"chats": True}).status_code == 403
    assert client.put(f"/chats-psicologo/{rid}/permiso-rayito", headers=hu, json={"chats": True}).json()["permiso_chats"]
    msgs = client.get(url, headers=hp).json()
    assert msgs[0]["emisor"] == "usuario" and msgs[0]["texto"] == "Hoy fue un día difícil" and len(msgs) == 2
    assert client.get(url, headers=hu).status_code == 403  # el paciente no usa esta ruta
    client.put(f"/chats-psicologo/{rid}/permiso-rayito", headers=hu, json={"chats": False})
    assert client.get(url, headers=hp).status_code == 403


def test_notificaciones_de_citas_mensajes_y_aprobacion(client, db, pareja):
    hp, hu, rid = pareja
    psi = client.get("/notificaciones", headers=hp).json()
    titulos = [n["titulo"] for n in psi["notificaciones"]]
    assert "Nueva cita" in titulos and "Tu perfil de psicólogo" in titulos and psi["sin_leer"] >= 2
    for h in (hu, hp):
        client.put(f"/chats-psicologo/{rid}/aceptar", headers=h, json={"acepto": True})
    client.post(f"/chats-psicologo/{rid}/mensajes", headers=hp, json={"texto": "Te comparto un ejercicio"})
    pac = client.get("/notificaciones", headers=hu).json()
    assert pac["notificaciones"][0]["titulo"] == "Mensaje nuevo"
    assert "ejercicio" not in pac["notificaciones"][0]["cuerpo"]  # el texto no va en la notificación
    assert client.post("/notificaciones/leer", headers=hu).json()["sin_leer"] == 0
    assert db.query(Notificacion).filter(Notificacion.leida_en.is_(None)).count() >= 1  # las del psicólogo siguen


def test_admin_ve_solo_la_respuesta_de_rayito_reportada(client, db, ia):
    hu = usuario_con_sesion(client, correo="paciente@x.mx")
    c = client.post("/chat/conversaciones", headers=hu).json()["id"]
    r = client.post(f"/chat/conversaciones/{c}/mensajes", headers=hu, json={"texto": "mi secreto"}).json()
    client.post(f"/chat/mensajes/{r['respuesta']['id']}/reporte", headers=hu, json={"motivo": "no_ayudo"})
    usuario_con_sesion(client, correo="admin@x.mx", edad=30)
    hacer_admin(db, "admin@x.mx")
    tok = client.post("/auth/login", json={"usuario": "admin@x.mx", "contrasena": "secreta123"}).json()["access_token"]
    ha = {"Authorization": f"Bearer {tok}"}
    reps = client.get("/admin/reportes-rayito", headers=ha).json()
    assert len(reps) == 1 and reps[0]["respuesta_rayito"] == r["respuesta"]["texto"]
    assert "mi secreto" not in str(reps)
    client.post(f"/admin/reportes-rayito/{reps[0]['id']}/revisado", headers=ha)
    assert client.get("/admin/reportes-rayito", headers=ha).json() == []
