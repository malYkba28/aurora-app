"""Llena la base de PRUEBAS con datos falsos (RNF10): psicólogos, usuarios, ánimo, chats, citas y juegos.

Solo funciona si DATABASE_URL apunta a una base cuyo nombre contiene "prueba" o "test", para que nunca
se mezclen datos falsos con los reales. Todas las cuentas falsas usan el dominio @prueba.aurora.

Uso (desde la carpeta backend, con el entorno .venv activo y el .env de pruebas):
    python scripts/datos_prueba.py            # crea los datos (si ya existen, primero bórralos)
    python scripts/datos_prueba.py --borrar   # borra todas las cuentas @prueba.aurora

Contraseña de todas las cuentas: Prueba1234
"""

import argparse
import random
import sys
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from fastapi.testclient import TestClient  # noqa: E402
from sqlalchemy import select  # noqa: E402
from sqlalchemy.engine import make_url  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

from app.cifrado import cifrar  # noqa: E402
from app.config import get_settings  # noqa: E402
from app.db import get_engine  # noqa: E402
from app.main import app  # noqa: E402
from app.models import Cita, Conversacion, MensajeIA, RegistroAnimo, Usuario  # noqa: E402
from app.security import ahora_utc  # noqa: E402

DOMINIO = "@prueba.aurora"
CLAVE = "Prueba1234"
NOMBRES = ["Sofía", "Mateo", "Valentina", "Santiago", "Regina", "Diego", "Camila", "Emiliano", "Ximena", "Leonardo",
           "Renata", "Iker", "Fernanda", "Sebastián", "Daniela", "Gael", "Mariana", "Alejandro", "Paula", "Andrés"]
APELLIDOS = ["García", "Hernández", "López", "Martínez", "González", "Pérez", "Ramírez", "Flores", "Torres", "Ruiz"]
PSICOLOGOS = [
    ("Laura Prueba Ríos", "Ansiedad y depresión", "ambas", 500),
    ("Carlos Prueba Medina", "Psicología clínica", "presencial", 450),
    ("Ana Prueba Solís", "Duelo", "videollamada", 400),
    ("Jorge Prueba Vega", "Terapia de pareja y familia", "ambas", 650),
    ("Lucía Prueba Ortega", "Psicología infantil y adolescente", "ambas", 550),
    ("Miguel Prueba Cruz", "Adicciones", "presencial", 500),  # se queda pendiente de aprobar
]
NOTAS_ANIMO = [None, None, "Dormí bien", "Mucho trabajo", "Salí a caminar", "Me sentí cansado", "Buen día con amigos"]
CHAT = [("Hoy tuve un día pesado en la escuela", "Gracias por contármelo. ¿Qué fue lo más difícil de tu día?"),
        ("Quiero aprender a relajarme", "Podemos intentar el globo de respiración juntos. ¿Te late?"),
        ("Me fue bien en mi examen", "¡Qué gusto! Date un momento para celebrarlo.")]


def base_de_pruebas() -> str | None:
    nombre = make_url(get_settings().database_url).database or ""
    return nombre if ("prueba" in nombre or "test" in nombre) else None


def fecha_con_edad(edad: int) -> str:
    hoy = date.today()
    return date(hoy.year - edad, 1, 15).isoformat()


def registrar(c: TestClient, nombre: str, correo: str, edad: int) -> dict:
    r = c.post("/auth/registro", json={"nombre": nombre, "correo": correo, "contrasena": CLAVE,
                                       "fecha_nacimiento": fecha_con_edad(edad)})
    if r.status_code != 201:
        raise SystemExit(f"No se pudo registrar {correo}: {r.text}\n¿Ya existen? Usa --borrar primero.")
    t = c.post("/auth/login", json={"usuario": correo, "contrasena": CLAVE}).json()
    return {"Authorization": f"Bearer {t['access_token']}"}


def ok(r, que: str):
    if r.status_code >= 400:
        raise SystemExit(f"Falló {que}: {r.status_code} {r.text}")
    return r.json() if r.content else None


def borrar() -> int:
    with Session(get_engine()) as db:
        cuentas = db.scalars(select(Usuario).where(Usuario.correo.like(f"%{DOMINIO}"))).all()
        for u in cuentas:
            db.delete(u)
        db.commit()
    print(f"Se borraron {len(cuentas)} cuentas {DOMINIO}.")
    return 0


def crear() -> int:
    rnd = random.Random(7)
    ahora = ahora_utc()
    with TestClient(app) as c, Session(get_engine()) as db:
        # Administrador
        registrar(c, "Admin Prueba", f"admin{DOMINIO}", 30)
        admin = db.scalars(select(Usuario).where(Usuario.correo == f"admin{DOMINIO}")).one()
        admin.rol = "admin"
        db.commit()
        ha = {"Authorization": "Bearer " + c.post("/auth/login", json={"usuario": f"admin{DOMINIO}",
                                                                        "contrasena": CLAVE}).json()["access_token"]}
        ok(c.post("/cuenta/aceptar-terminos", headers=ha, json={"terminos": True, "privacidad": True}), "términos")

        # Psicólogos (5 aprobados y 1 pendiente), con horario de lunes a viernes de 9 a 14
        psis = []
        for i, (nombre, esp, modalidad, precio) in enumerate(PSICOLOGOS, start=1):
            h = registrar(c, nombre, f"psi{i}{DOMINIO}", 30 + i * 3)
            perfil = ok(c.post("/psicologos/solicitud", headers=h, json={
                "cedula": f"9{i:07d}", "especialidad": esp, "descripcion": "Perfil de prueba con datos falsos.",
                "precio_mxn": precio, "modalidad": modalidad,
                "direccion_consultorio": None if modalidad == "videollamada" else f"Calle Falsa {i}, Tepic",
                "municipio": "Tepic", "duracion_cita_min": 50}), "solicitud de psicólogo")
            if i < len(PSICOLOGOS):
                ok(c.post(f"/admin/psicologos/{perfil['id']}/decision", headers=ha, json={"aprobar": True}), "aprobar")
                ok(c.put("/psicologos/yo/disponibilidad", headers=h, json=[
                    {"dia_semana": d, "hora_inicio": "09:00", "hora_fin": "14:00"} for d in range(5)]), "horario")
                psis.append((perfil["id"], h))

        # Usuarios con ánimo, contactos, chats, juegos, citas
        citas_hechas = 0
        for n in range(1, 21):
            nombre = f"{NOMBRES[n - 1]} {rnd.choice(APELLIDOS)}"
            correo = f"usuario{n:02d}{DOMINIO}"
            h = registrar(c, nombre, correo, rnd.randint(18, 55))
            ok(c.post("/cuenta/aceptar-terminos", headers=h, json={"terminos": True, "privacidad": True}), "términos")
            ok(c.put("/avatar", headers=h, json={"tipo_base": rnd.choice(["persona", "animal", "emoji"]),
                                                 "configuracion": {"color": rnd.choice(["#B8A9E0", "#FFD36E",
                                                                                         "#8FD3C1"])}}), "avatar")
            uid = db.scalars(select(Usuario.id).where(Usuario.correo == correo)).one()
            for d in range(30):
                if rnd.random() < 0.6:
                    db.add(RegistroAnimo(usuario_id=uid, valor=rnd.choice([2, 3, 3, 4, 4, 4, 5]),
                                         nota=cifrar(n_) if (n_ := rnd.choice(NOTAS_ANIMO)) else None,
                                         creado_en=ahora - timedelta(days=d, hours=rnd.randint(0, 10))))
            conv = Conversacion(usuario_id=uid, iniciada_en=ahora - timedelta(days=rnd.randint(1, 20)))
            db.add(conv)
            db.flush()
            for t_usuario, t_rayito in rnd.sample(CHAT, 2):
                db.add(MensajeIA(conversacion_id=conv.id, emisor="usuario", contenido=cifrar(t_usuario),
                                 nivel_riesgo="sin_riesgo", tipo_riesgo="ninguno", creado_en=conv.iniciada_en))
                db.add(MensajeIA(conversacion_id=conv.id, emisor="rayito", contenido=cifrar(t_rayito),
                                 modelo="datos-de-prueba", creado_en=conv.iniciada_en))
            db.commit()
            ok(c.post("/contactos", headers=h, json={"nombre": "Contacto Prueba", "telefono": f"311000{n:04d}",
                                                     "parentesco": "amigo"}), "contacto")
            for _ in range(rnd.randint(0, 3)):
                ok(c.post("/juegos/partidas", headers=h, json={"juego": rnd.choice(["burbujas", "memorama",
                                                                                     "respiracion"]),
                                                               "segundos": rnd.randint(60, 400)}), "partida")
            if rnd.random() < 0.4:
                ok(c.post("/gratitud", headers=h, json={"texto": "Agradezco un día tranquilo (prueba)"}), "gratitud")
            if n % 7 == 0:
                ok(c.post("/soporte", headers=h, json={"tema": "app", "mensaje": "Mensaje de soporte de prueba"}),
                   "soporte")
            # Citas: la mitad de los usuarios agenda; de ellos, algunos ya tuvieron una cita y la califican
            if n % 2 == 0:
                pid, hp = psis[n % len(psis)]
                libres = ok(c.get(f"/psicologos/{pid}/horarios?dias=14", headers=h), "horarios")
                if libres:
                    cita = ok(c.post("/citas", headers=h, json={
                        "psicologo_id": pid, "inicio": rnd.choice(libres[:10])["inicio"],
                        "modalidad": "videollamada" if PSICOLOGOS[n % len(psis)][2] != "presencial"
                        else "presencial"}), "agendar")
                    citas_hechas += 1
                    if n % 4 == 0:  # la pasamos al pasado como realizada
                        ci = db.get(Cita, cita["id"])
                        dur = ci.fin - ci.inicio
                        ci.inicio = ahora - timedelta(days=rnd.randint(2, 20))
                        ci.fin, ci.estado = ci.inicio + dur, "completada"
                        db.commit()
                        ok(c.post(f"/citas/{cita['id']}/calificar", headers=h,
                                  json={"estrellas": rnd.randint(4, 5), "comentario": "Muy amable (prueba)"}),
                           "calificar")
    print("Listo. Datos falsos creados:")
    print(f"  - admin{DOMINIO} (administrador)")
    print(f"  - psi1{DOMINIO} … psi5{DOMINIO} aprobados; psi6{DOMINIO} pendiente de aprobar")
    print(f"  - usuario01{DOMINIO} … usuario20{DOMINIO} con ánimo, chats, contactos y juegos")
    print(f"  - {citas_hechas} citas")
    print(f"  Contraseña de todas: {CLAVE}")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--borrar", action="store_true", help=f"borra todas las cuentas {DOMINIO}")
    a = ap.parse_args()
    nombre = base_de_pruebas()
    if nombre is None:
        print('Por seguridad solo funciona con una base de PRUEBAS (su nombre debe contener "prueba" o "test").')
        print("Revisa DATABASE_URL en tu .env. Ver backend/README.md → Entorno de pruebas.")
        return 1
    print(f"Base de pruebas: {nombre}")
    return borrar() if a.borrar else crear()


if __name__ == "__main__":
    sys.exit(main())
