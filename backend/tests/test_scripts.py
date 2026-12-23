import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))

from crear_base_pruebas import CARPETA, para_base, partir_sql  # noqa: E402


def test_partir_sql_respeta_comillas_comentarios_y_delimiter():
    sql = """-- comentario; con punto y coma
CREATE TABLE a (x VARCHAR(5) DEFAULT 'a;b'); /* otro; */ INSERT INTO a VALUES ('c');
DELIMITER //
CREATE TRIGGER t BEFORE DELETE ON a FOR EACH ROW BEGIN SET @x = 1; END//
DELIMITER ;
PREPARE s FROM @q; EXECUTE s;"""
    assert partir_sql(sql) == [
        "CREATE TABLE a (x VARCHAR(5) DEFAULT 'a;b')",
        "INSERT INTO a VALUES ('c')",
        "CREATE TRIGGER t BEFORE DELETE ON a FOR EACH ROW BEGIN SET @x = 1; END",
        "PREPARE s FROM @q",
        "EXECUTE s",
    ]


def test_para_base_solo_cambia_create_database_y_use():
    assert para_base("USE aurora", "aurora_pruebas") == "USE aurora_pruebas"
    assert para_base("CREATE DATABASE IF NOT EXISTS aurora\n  CHARACTER SET utf8mb4", "aurora_pruebas").startswith(
        "CREATE DATABASE IF NOT EXISTS aurora_pruebas\n")
    assert para_base("SELECT 'aurora'", "x") == "SELECT 'aurora'"


def test_todas_las_migraciones_se_pueden_partir():
    archivos = sorted(CARPETA.glob("[0-9][0-9]_*.sql"))
    assert len(archivos) >= 9
    for a in archivos:
        sentencias = partir_sql(a.read_text(encoding="utf-8"))
        assert sentencias and all(s.strip() for s in sentencias)
        # ninguna migración debe depender del nombre "aurora" fuera de CREATE DATABASE / USE
        for s in sentencias:
            assert "'aurora'" not in para_base(s, "aurora_pruebas"), (a.name, s[:80])
