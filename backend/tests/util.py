from datetime import date


def fecha_con_edad(anios: int) -> str:
    hoy = date.today()
    try:
        return hoy.replace(year=hoy.year - anios).isoformat()
    except ValueError:
        return hoy.replace(year=hoy.year - anios, day=28).isoformat()


def usuario_con_sesion(client, correo="ana@example.com", edad=20) -> dict:
    """Registra un usuario, inicia sesión y devuelve los encabezados con su token."""
    client.post("/auth/registro", json={"nombre": "Ana López", "correo": correo, "contrasena": "secreta123",
                                         "fecha_nacimiento": fecha_con_edad(edad)})
    t = client.post("/auth/login", json={"usuario": correo, "contrasena": "secreta123"}).json()
    return {"Authorization": f"Bearer {t['access_token']}"}
