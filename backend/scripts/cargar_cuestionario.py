"""Carga los textos OFICIALES de un cuestionario (PHQ9_ASQ o GAD7) en la base de datos.

Uso (desde la carpeta backend, con el entorno .venv activo):
    python scripts/cargar_cuestionario.py ../database/cuestionarios/PHQ9_ASQ.json

El archivo se hace copiando la plantilla (*.plantilla.json) y pegando los textos oficiales.
El script se niega a cargar si queda algún "PEGAR_TEXTO_OFICIAL" o "PEGAR_VERSION_OFICIAL".
Si el cuestionario ya tenía preguntas y ya hay respuestas, NO las borra: crea una versión nueva.
"""

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from sqlalchemy import func, select  # noqa: E402

from app.db import get_engine  # noqa: E402
from app.models import AplicacionCuestionario, Cuestionario, Pregunta  # noqa: E402

CODIGOS = {"PHQ9_ASQ", "GAD7"}
TIPOS = {"escala_0_3", "si_no"}


def validar(d: dict) -> list[str]:
    errores = []
    if "PEGAR_" in json.dumps(d.get("preguntas", [])) + str(d.get("version")) + json.dumps(d.get("opciones_escala_0_3")):
        errores.append("Todavía hay textos de plantilla (PEGAR_...) sin reemplazar")
    if d.get("codigo") not in CODIGOS:
        errores.append(f"codigo debe ser uno de {sorted(CODIGOS)}")
    preguntas = d.get("preguntas") or []
    if not preguntas:
        errores.append("No hay preguntas")
    ordenes = [p.get("orden") for p in preguntas]
    if len(set(ordenes)) != len(ordenes):
        errores.append("Hay números de orden repetidos")
    for p in preguntas:
        if p.get("tipo_respuesta") not in TIPOS:
            errores.append(f"Pregunta {p.get('orden')}: tipo_respuesta inválido")
        if not str(p.get("texto", "")).strip():
            errores.append(f"Pregunta {p.get('orden')}: texto vacío")
        if p.get("es_agudeza") and not p.get("es_tamizaje_riesgo"):
            errores.append(f"Pregunta {p.get('orden')}: la de agudeza también debe ser de tamizaje de riesgo")
    if any(p.get("tipo_respuesta") == "escala_0_3" for p in preguntas):
        ops = d.get("opciones_escala_0_3")
        if not (isinstance(ops, list) and len(ops) == 4 and all(str(o).strip() for o in ops)):
            errores.append("opciones_escala_0_3 debe tener exactamente 4 textos")
    if sum(1 for p in preguntas if p.get("es_agudeza")) > 1:
        errores.append("Solo puede haber una pregunta de agudeza")
    return errores


def cargar(d: dict, session) -> int:
    actual = session.scalars(select(Cuestionario).where(Cuestionario.codigo == d["codigo"])
                             .order_by(Cuestionario.id.desc())).first()
    if actual is None:
        raise SystemExit(f"No existe el cuestionario {d['codigo']} (¿corriste database/01_esquema_etapa1.sql?)")
    tiene_preguntas = session.scalar(select(func.count()).select_from(Pregunta)
                                     .where(Pregunta.cuestionario_id == actual.id)) > 0
    tiene_respuestas = session.scalar(select(func.count()).select_from(AplicacionCuestionario)
                                      .where(AplicacionCuestionario.cuestionario_id == actual.id)) > 0
    if tiene_preguntas and tiene_respuestas:
        actual.activo = False  # se conserva para no perder las respuestas viejas
        destino = Cuestionario(codigo=d["codigo"], nombre=actual.nombre, version=d["version"],
                               idioma=actual.idioma, fuente=d.get("fuente") or actual.fuente, activo=True)
        session.add(destino)
        session.flush()
    else:
        destino = actual
        destino.version, destino.fuente, destino.activo = d["version"], d.get("fuente") or actual.fuente, True
        for p in session.scalars(select(Pregunta).where(Pregunta.cuestionario_id == destino.id)).all():
            session.delete(p)
        session.flush()
    for p in d["preguntas"]:
        session.add(Pregunta(cuestionario_id=destino.id, orden=p["orden"], texto=p["texto"].strip(),
                             tipo_respuesta=p["tipo_respuesta"], es_tamizaje_riesgo=bool(p.get("es_tamizaje_riesgo")),
                             es_agudeza=bool(p.get("es_agudeza")),
                             opciones=d["opciones_escala_0_3"] if p["tipo_respuesta"] == "escala_0_3" else None))
    session.commit()
    return len(d["preguntas"])


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    d = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    errores = validar(d)
    if errores:
        raise SystemExit("No se cargó nada:\n- " + "\n- ".join(errores))
    from sqlalchemy.orm import Session
    with Session(get_engine()) as s:
        n = cargar(d, s)
    print(f"Listo: {n} preguntas de {d['codigo']} cargadas.")


if __name__ == "__main__":
    main()
