"""Prueba la lógica de ClienteIA (dos etapas de clasificación) sin llamar a la API real."""

from types import SimpleNamespace

from app.rayito import ClienteIA, _validar


class APIFalsa:
    def __init__(self, respuestas):
        self.respuestas = respuestas  # {modelo: texto}
        self.modelos_llamados = []
        self.messages = self

    def create(self, model, max_tokens, system, messages):
        self.modelos_llamados.append(model)
        return SimpleNamespace(content=[SimpleNamespace(type="text", text=self.respuestas[model])])


def cliente(respuestas):
    c = ClienteIA.__new__(ClienteIA)
    c._cliente = APIFalsa(respuestas)
    c.modelo_chat, c.modelo_riesgo = "haiku", "sonnet"
    return c


HIST = [{"role": "user", "content": "hola"}]


def test_sin_riesgo_no_llama_a_sonnet():
    c = cliente({"haiku": '{"nivel": "sin_riesgo", "tipo": "ninguno"}'})
    r = c.clasificar(HIST)
    assert (r.nivel, r.modelo) == ("sin_riesgo", "haiku")
    assert c._cliente.modelos_llamados == ["haiku"]


def test_posible_riesgo_lo_confirma_sonnet():
    c = cliente({"haiku": '{"nivel": "moderado", "tipo": "autolesiones"}',
                 "sonnet": 'Resultado: {"nivel": "sin_riesgo", "tipo": "ninguno"}'})
    r = c.clasificar(HIST)
    assert (r.nivel, r.modelo) == ("sin_riesgo", "sonnet")
    assert c._cliente.modelos_llamados == ["haiku", "sonnet"]


def test_respuesta_invalida_de_haiku_va_a_sonnet():
    c = cliente({"haiku": "no sé", "sonnet": '{"nivel": "muy_alto", "tipo": "intencion_suicida"}'})
    assert c.clasificar(HIST).nivel == "muy_alto"


def test_si_sonnet_falla_se_usa_haiku():
    c = cliente({"haiku": '{"nivel": "moderado", "tipo": "dano_otros"}', "sonnet": "???"})
    r = c.clasificar(HIST)
    assert (r.nivel, r.tipo, r.modelo) == ("moderado", "dano_otros", "haiku")


def test_ambos_fallan():
    assert cliente({"haiku": "x", "sonnet": "y"}).clasificar(HIST) is None


def test_validar_normaliza():
    assert _validar({"nivel": "sin_riesgo", "tipo": "autolesiones"}) == ("sin_riesgo", "ninguno")
    assert _validar({"nivel": "moderado", "tipo": "ninguno"}) == ("moderado", "pensamientos_muerte")
    assert _validar({"nivel": "alto", "tipo": "ninguno"}) is None
