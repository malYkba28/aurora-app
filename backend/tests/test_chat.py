from tests.util import usuario_con_sesion


def nueva_conv(client, h):
    return client.post("/chat/conversaciones", headers=h).json()["id"]


def enviar(client, h, conv, texto):
    return client.post(f"/chat/conversaciones/{conv}/mensajes", json={"texto": texto}, headers=h)


def test_chat_normal(client, ia):
    h = usuario_con_sesion(client)
    conv = nueva_conv(client, h)
    r = enviar(client, h, conv, "Hola Rayito, tuve un buen día")
    assert r.status_code == 200
    d = r.json()
    assert d["respuesta"]["texto"] == "Hola, soy Rayito"
    assert d["nivel_riesgo"] == "sin_riesgo"
    assert d["acciones"]["mostrar_linea_crisis"] is False and d["acciones"]["alerta_id"] is None
    assert d["mensajes_restantes_hoy"] == 19
    mensajes = client.get(f"/chat/conversaciones/{conv}/mensajes", headers=h).json()
    assert [m["emisor"] for m in mensajes] == ["usuario", "rayito"]
    # La IA recibe el nombre y el aviso de que no es psicólogo
    system, historial = ia.llamadas_responder[-1]
    assert "Ana" in system and "NO eres psicólogo" in system
    assert historial[-1] == {"role": "user", "content": "Hola Rayito, tuve un buen día"}


def test_chat_historial_alterna(client, ia):
    h = usuario_con_sesion(client)
    conv = nueva_conv(client, h)
    enviar(client, h, conv, "uno")
    enviar(client, h, conv, "dos")
    _, historial = ia.llamadas_responder[-1]
    assert [m["role"] for m in historial] == ["user", "assistant", "user"]


def test_riesgo_moderado_pregunta_antes_de_avisar(client):
    h = usuario_con_sesion(client)
    conv = nueva_conv(client, h)
    d = enviar(client, h, conv, "a veces quisiera no despertar").json()
    assert d["nivel_riesgo"] == "moderado" and d["tipo_riesgo"] == "pensamientos_muerte"
    a = d["acciones"]
    assert a["preguntar_aviso_psicologo"] and a["mostrar_linea_crisis"] and a["sugerir_cita"]
    assert a["alerta_id"] is None  # no se avisa sin permiso
    mid = d["mensaje_usuario"]["id"]
    # Si dice que no, no se crea alerta
    assert client.post(f"/chat/mensajes/{mid}/aviso", json={"acepta": False}, headers=h).json()["alerta_id"] is None
    # Si dice que sí, se crea
    r = client.post(f"/chat/mensajes/{mid}/aviso", json={"acepta": True}, headers=h).json()
    assert r["alerta_id"] is not None
    # Repetir no crea otra
    assert client.post(f"/chat/mensajes/{mid}/aviso", json={"acepta": True}, headers=h).json()["alerta_id"] == r["alerta_id"]


def test_riesgo_muy_alto_alerta_automatica(client, ia):
    h = usuario_con_sesion(client)
    conv = nueva_conv(client, h)
    d = enviar(client, h, conv, "ya decidi hacerlo esta noche").json()
    assert d["nivel_riesgo"] == "muy_alto"
    a = d["acciones"]
    assert a["alerta_id"] is not None and a["mostrar_boton_emergencia"] and a["mostrar_linea_crisis"]
    assert a["preguntar_aviso_psicologo"] is False
    system, _ = ia.llamadas_responder[-1]
    assert "RIESGO MUY ALTO" in system


def test_limite_diario_con_excepcion_por_riesgo(client):
    h = usuario_con_sesion(client)
    conv = nueva_conv(client, h)
    for i in range(20):
        assert enviar(client, h, conv, f"mensaje {i}").status_code == 200
    r = enviar(client, h, conv, "uno más")
    assert r.status_code == 429
    # Aunque llegó al límite, si hay riesgo Rayito responde
    r = enviar(client, h, conv, "ya decidi hacerlo")
    assert r.status_code == 200 and r.json()["nivel_riesgo"] == "muy_alto"


def test_si_falla_la_clasificacion_se_muestran_recursos(client, ia):
    ia.fallar_clasificacion = True
    h = usuario_con_sesion(client)
    conv = nueva_conv(client, h)
    d = enviar(client, h, conv, "hola").json()
    assert d["nivel_riesgo"] == "moderado" and d["acciones"]["mostrar_linea_crisis"]


def test_menor_recibe_indicaciones_especiales(client, ia):
    h = usuario_con_sesion(client, edad=16)
    conv = nueva_conv(client, h)
    enviar(client, h, conv, "hola")
    system, _ = ia.llamadas_responder[-1]
    assert "16 o 17 años" in system


def test_conversacion_ajena(client):
    h1 = usuario_con_sesion(client, "a@x.com")
    h2 = usuario_con_sesion(client, "b@x.com")
    conv = nueva_conv(client, h1)
    d = enviar(client, h1, conv, "a veces quisiera no despertar").json()
    assert client.get(f"/chat/conversaciones/{conv}/mensajes", headers=h2).status_code == 404
    assert enviar(client, h2, conv, "hola").status_code == 404
    assert client.post(f"/chat/mensajes/{d['mensaje_usuario']['id']}/aviso", json={"acepta": True},
                       headers=h2).status_code == 404


def test_sin_clave_de_api(client):
    from app.main import app
    from app.rayito import get_cliente_ia
    app.dependency_overrides[get_cliente_ia] = lambda: None
    h = usuario_con_sesion(client)
    conv = nueva_conv(client, h)
    r = enviar(client, h, conv, "hola")
    assert r.status_code == 503 and "emergencia" in r.json()["detail"]
