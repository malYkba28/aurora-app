import json
from pathlib import Path

import pytest

from app.db import get_db
from app.main import app
from app.models import Alerta, Cuestionario, Pregunta
from app.tamizaje import PreguntaInfo, calificar, faltantes, interpretar_complementarias, severidad
from scripts.cargar_cuestionario import cargar, validar
from tests.util import usuario_con_sesion

RAIZ = Path(__file__).resolve().parents[2]


# ---------- lógica pura ----------

PHQ_ASQ = [PreguntaInfo(i, i, "escala_0_3", i == 9, False) for i in range(1, 10)] + \
          [PreguntaInfo(10 + i, 10 + i, "si_no", True, False) for i in range(4)] + \
          [PreguntaInfo(14, 14, "si_no", True, True)]


def resp(**cambios):
    base = {p.id: 0 for p in PHQ_ASQ if not p.es_agudeza}
    base.update({int(k[1:]): v for k, v in cambios.items()})
    return base


def test_calificar_negativo():
    assert calificar(PHQ_ASQ, resp(p1=3, p2=2)) == (5, "negativo")


def test_pregunta_9_positiva_es_no_agudo():
    assert calificar(PHQ_ASQ, resp(p9=1, p14=0)) == (1, "positivo_no_agudo")


def test_asq_positivo_agudo():
    assert calificar(PHQ_ASQ, resp(p10=1, p14=1))[1] == "positivo_agudo"


def test_agudeza_solo_obligatoria_si_hay_riesgo():
    assert faltantes(PHQ_ASQ, resp()) == []
    assert faltantes(PHQ_ASQ, resp(p11=1)) == [14]


def test_gad7_sin_tamizaje():
    gad = [PreguntaInfo(i, i, "escala_0_3", False, False) for i in range(1, 8)]
    assert calificar(gad, {i: 2 for i in range(1, 8)}) == (14, None)


@pytest.mark.parametrize("si,esperado", [
    (set(), ("sin_riesgo", "ninguno")),
    ({1}, ("moderado", "pensamientos_muerte")),
    ({1, 2}, ("moderado", "intencion_suicida")),
    ({1, 2, 4}, ("muy_alto", "intencion_suicida")),
    ({7}, ("muy_alto", "intencion_suicida")),
    ({1, 2, 3}, ("muy_alto", "intencion_suicida")),   # plan sin intención: ante la duda, más alto
    ({5}, ("moderado", "intencion_suicida")),
    ({5, 6}, ("muy_alto", "intencion_suicida")),       # intento reciente
])
def test_interpretar_complementarias(si, esperado):
    assert interpretar_complementarias({k: int(k in si) for k in range(1, 8)}) == esperado


def test_severidad():
    assert severidad("PHQ9_ASQ", 4) == "mínimos"
    assert severidad("PHQ9_ASQ", 12) == "moderados"
    assert severidad("PHQ9_ASQ", 27) == "severos"
    assert severidad("GAD7", 15) == "severos"
    assert severidad("COMPLEMENTARIAS", 3) is None


# ---------- plantillas y cargador ----------

def test_plantillas_no_se_pueden_cargar_sin_textos_oficiales():
    for n in ("PHQ9_ASQ", "GAD7"):
        d = json.loads((RAIZ / "database" / "cuestionarios" / f"{n}.plantilla.json").read_text(encoding="utf-8"))
        assert any("PEGAR_" in e for e in validar(d))


def plantilla_llena(nombre):
    texto = (RAIZ / "database" / "cuestionarios" / f"{nombre}.plantilla.json").read_text(encoding="utf-8")
    d = json.loads(texto.replace("PEGAR_TEXTO_OFICIAL", "Texto de prueba").replace("PEGAR_VERSION_OFICIAL", "prueba-1"))
    assert validar(d) == []
    return d


def test_plantillas_tienen_la_estructura_correcta():
    d = plantilla_llena("PHQ9_ASQ")
    assert len(d["preguntas"]) == 14
    assert [p["orden"] for p in d["preguntas"] if p["es_tamizaje_riesgo"]] == [9, 10, 11, 12, 13, 14]
    assert [p["orden"] for p in d["preguntas"] if p["es_agudeza"]] == [14]
    assert len(plantilla_llena("GAD7")["preguntas"]) == 7


# ---------- API ----------

def sembrar(db, con_textos=True):
    """Simula la base después de 01 + 03 y, si con_textos, de cargar los textos oficiales."""
    for codigo in ("PHQ9_ASQ", "GAD7"):
        db.add(Cuestionario(codigo=codigo, nombre=codigo, version="pendiente", fuente="x"))
    comp = Cuestionario(codigo="COMPLEMENTARIAS", nombre="Complementarias", version="borrador-1")
    db.add(comp)
    db.flush()
    for i in range(1, 8):
        db.add(Pregunta(cuestionario_id=comp.id, orden=i, texto=f"C{i}", tipo_respuesta="si_no",
                        es_tamizaje_riesgo=True, es_agudeza=(i == 7)))
    db.commit()
    if con_textos:
        cargar(plantilla_llena("PHQ9_ASQ"), db)
        cargar(plantilla_llena("GAD7"), db)


@pytest.fixture()
def db(client):
    s = next(app.dependency_overrides[get_db]())
    yield s
    s.close()


def ids(client, h):
    qs = client.get("/cuestionarios/inicial", headers=h).json()
    return {q["codigo"]: [p["id"] for p in q["preguntas"]] for q in qs}


def contestar(client, h, codigo, ids_, valores, **extra):
    return client.post(f"/cuestionarios/{codigo}/respuestas", headers=h, json={
        "respuestas": [{"pregunta_id": i, "valor": v} for i, v in zip(ids_, valores) if v is not None], **extra})


def test_sin_textos_oficiales_responde_503(client, db):
    sembrar(db, con_textos=False)
    h = usuario_con_sesion(client)
    assert client.get("/cuestionarios/inicial", headers=h).status_code == 503


def test_api_marca_preguntas_de_riesgo_y_agudeza(client, db):
    sembrar(db)
    h = usuario_con_sesion(client)
    phq = client.get("/cuestionarios/inicial", headers=h).json()[0]["preguntas"]
    riesgo = [p["orden"] for p in phq if p["es_tamizaje_riesgo"]]
    agudeza = [p["orden"] for p in phq if p["solo_si_hay_riesgo"]]
    assert riesgo == [9, 10, 11, 12, 13] and agudeza == [14]
    comp = client.get("/cuestionarios/complementarias", headers=h).json()["preguntas"]
    assert not comp[6]["es_tamizaje_riesgo"] and comp[6]["solo_si_hay_riesgo"]


def test_flujo_negativo_y_estado_de_cuenta(client, db):
    sembrar(db)
    h = usuario_con_sesion(client)
    i = ids(client, h)
    assert client.get("/cuestionarios/inicial", headers=h).json()[0]["preguntas"][0]["opciones"][0] == "Texto de prueba (0)"
    r = contestar(client, h, "PHQ9_ASQ", i["PHQ9_ASQ"], [1] * 8 + [0] + [0] * 4 + [None])
    assert r.status_code == 201
    d = r.json()
    assert d["siguiente"] == "continuar" and d["acciones"]["alerta_id"] is None
    assert "puntaje" not in json.dumps(d)  # el puntaje no se muestra al usuario
    assert client.get("/cuenta/estado", headers=h).json()["cuestionario_completado"] is False
    contestar(client, h, "GAD7", i["GAD7"], [2] * 7)
    assert client.get("/cuenta/estado", headers=h).json()["cuestionario_completado"] is True


def test_faltan_respuestas_o_invalidas(client, db):
    sembrar(db)
    h = usuario_con_sesion(client)
    i = ids(client, h)["GAD7"]
    assert contestar(client, h, "GAD7", i, [1] * 6 + [None]).status_code == 422
    assert contestar(client, h, "GAD7", i, [1] * 6 + [4]).status_code == 422
    # La pregunta de agudeza es obligatoria si hubo riesgo
    j = ids(client, h)["PHQ9_ASQ"]
    assert contestar(client, h, "PHQ9_ASQ", j, [0] * 8 + [2] + [0] * 4 + [None]).status_code == 422


def test_no_agudo_lleva_a_complementarias_y_aviso(client, db):
    sembrar(db)
    h = usuario_con_sesion(client)
    j = ids(client, h)["PHQ9_ASQ"]
    d = contestar(client, h, "PHQ9_ASQ", j, [0] * 8 + [1] + [0] * 4 + [0]).json()
    assert d["siguiente"] == "preguntas_complementarias" and d["acciones"]["mostrar_linea_crisis"]
    assert d["acciones"]["alerta_id"] is None

    comp = client.get("/cuestionarios/complementarias", headers=h).json()
    cids = [p["id"] for p in comp["preguntas"]]
    assert comp["preguntas"][0]["opciones"] == ["No", "Sí"]
    r = contestar(client, h, "COMPLEMENTARIAS", cids, [1, 1, 0, 0, 0, 0, 0], aplicacion_origen_id=d["aplicacion_id"])
    c = r.json()
    assert c["acciones"]["preguntar_aviso_psicologo"] is True and c["acciones"]["alerta_id"] is None
    av = client.post(f"/cuestionarios/aplicaciones/{c['aplicacion_id']}/aviso", json={"acepta": True}, headers=h).json()
    assert av["alerta_id"] is not None
    a = db.get(Alerta, av["alerta_id"])
    assert (a.origen, a.nivel, a.tipo_riesgo, a.consentimiento_usuario) == ("cuestionario", "moderado",
                                                                           "intencion_suicida", True)


def test_agudo_crea_alerta_automatica(client, db):
    sembrar(db)
    h = usuario_con_sesion(client)
    j = ids(client, h)["PHQ9_ASQ"]
    d = contestar(client, h, "PHQ9_ASQ", j, [0] * 9 + [1, 0, 0, 0] + [1]).json()
    assert d["siguiente"] == "emergencia"
    assert d["acciones"]["alerta_id"] is not None and d["acciones"]["mostrar_boton_emergencia"]


def test_complementarias_muy_alto(client, db):
    sembrar(db)
    h = usuario_con_sesion(client)
    cids = [p["id"] for p in client.get("/cuestionarios/complementarias", headers=h).json()["preguntas"]]
    d = contestar(client, h, "COMPLEMENTARIAS", cids, [1, 1, 0, 1, 0, 0, 0]).json()
    assert d["siguiente"] == "emergencia" and d["acciones"]["alerta_id"] is not None


def test_aviso_ajeno_o_no_aplica(client, db):
    sembrar(db)
    h1 = usuario_con_sesion(client, "a@x.com")
    h2 = usuario_con_sesion(client, "b@x.com")
    i = ids(client, h1)["GAD7"]
    ap = contestar(client, h1, "GAD7", i, [0] * 7).json()["aplicacion_id"]
    assert client.post(f"/cuestionarios/aplicaciones/{ap}/aviso", json={"acepta": True}, headers=h2).status_code == 404
    assert client.post(f"/cuestionarios/aplicaciones/{ap}/aviso", json={"acepta": True}, headers=h1).status_code == 409


def test_rayito_recibe_contexto_del_cuestionario(client, db, ia):
    sembrar(db)
    h = usuario_con_sesion(client)
    i = ids(client, h)
    contestar(client, h, "PHQ9_ASQ", i["PHQ9_ASQ"], [2] * 6 + [0, 0, 0] + [0] * 4 + [None])  # 12 → moderados
    conv = client.post("/chat/conversaciones", headers=h).json()["id"]
    client.post(f"/chat/conversaciones/{conv}/mensajes", json={"texto": "hola"}, headers=h)
    system, _ = ia.llamadas_responder[-1]
    assert "ánimo bajo moderados" in system and "NO es un diagnóstico" in system


def test_cargar_otra_vez_con_respuestas_crea_version_nueva(client, db):
    sembrar(db)
    h = usuario_con_sesion(client)
    i = ids(client, h)["GAD7"]
    contestar(client, h, "GAD7", i, [0] * 7)
    cargar(plantilla_llena("GAD7"), db)
    activos = db.query(Cuestionario).filter_by(codigo="GAD7", activo=True).count()
    assert activos == 1 and db.query(Cuestionario).filter_by(codigo="GAD7").count() == 2
    assert client.get("/cuestionarios/inicial", headers=h).status_code == 200
