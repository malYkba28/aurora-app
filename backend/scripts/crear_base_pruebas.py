"""Crea una base de datos de PRUEBAS separada (RNF10) con todas las migraciones de database/.

La base de pruebas nunca debe ser la de producción. Su nombre tiene que contener "prueba" o "test".

Uso (desde la carpeta backend, con el entorno .venv activo):
    python scripts/crear_base_pruebas.py
    python scripts/crear_base_pruebas.py --nombre aurora_pruebas --usuario root --app-usuario aurora_app
    python scripts/crear_base_pruebas.py --reemplazar     (la borra y la crea de nuevo)

Pide la contraseña del usuario de MySQL con permisos de administrador (por ejemplo root).
Al final da permisos sobre la base nueva al usuario que usa el backend (--app-usuario).
"""

import argparse
import getpass
import re
import sys
from pathlib import Path

import pymysql

CARPETA = Path(__file__).resolve().parents[2] / "database"


def partir_sql(texto: str) -> list[str]:
    """Separa un archivo .sql en sentencias. Respeta comillas, comentarios y DELIMITER (triggers)."""
    sentencias, actual, delim = [], [], ";"
    i, n = 0, len(texto)
    comilla = None
    while i < n:
        inicio_linea = i == 0 or texto[i - 1] == "\n"
        if comilla is None and inicio_linea:
            fin = texto.find("\n", i)
            linea = texto[i:fin if fin != -1 else n]
            m = re.match(r"\s*DELIMITER\s+(\S+)\s*$", linea, re.IGNORECASE)
            if m:
                delim = m.group(1)
                i = (fin + 1) if fin != -1 else n
                continue
        c = texto[i]
        if comilla:
            actual.append(c)
            if c == "\\" and i + 1 < n:
                actual.append(texto[i + 1])
                i += 2
                continue
            if c == comilla:
                comilla = None
            i += 1
            continue
        if texto.startswith("--", i) or c == "#":
            fin = texto.find("\n", i)
            i = fin if fin != -1 else n
            continue
        if texto.startswith("/*", i):
            fin = texto.find("*/", i + 2)
            i = (fin + 2) if fin != -1 else n
            continue
        if c in ("'", '"', "`"):
            comilla = c
            actual.append(c)
            i += 1
            continue
        if texto.startswith(delim, i):
            s = "".join(actual).strip()
            if s:
                sentencias.append(s)
            actual = []
            i += len(delim)
            continue
        actual.append(c)
        i += 1
    s = "".join(actual).strip()
    if s:
        sentencias.append(s)
    return sentencias


def para_base(sentencia: str, nombre: str) -> str:
    """Cambia el nombre de la base en CREATE DATABASE y USE."""
    return re.sub(r"^(CREATE DATABASE IF NOT EXISTS|USE)\s+aurora\b", rf"\1 {nombre}", sentencia, flags=re.IGNORECASE)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--nombre", default="aurora_pruebas")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--puerto", type=int, default=3306)
    ap.add_argument("--usuario", default="root")
    ap.add_argument("--app-usuario", default="aurora_app", help="usuario de MySQL del backend")
    ap.add_argument("--contrasena", help="si no se da, se pregunta")
    ap.add_argument("--reemplazar", action="store_true", help="borra la base de pruebas si ya existe y la crea de nuevo")
    a = ap.parse_args()
    if not re.fullmatch(r"[a-z0-9_]+", a.nombre) or not ("prueba" in a.nombre or "test" in a.nombre):
        print('El nombre debe tener solo minúsculas, números o _ y contener "prueba" o "test".')
        return 1
    clave = a.contrasena if a.contrasena is not None else getpass.getpass(f"Contraseña de MySQL para {a.usuario}: ")
    con = pymysql.connect(host=a.host, port=a.puerto, user=a.usuario, password=clave, charset="utf8mb4",
                          autocommit=True)
    try:
        with con.cursor() as cur:
            if cur.execute("SHOW DATABASES LIKE %s", (a.nombre,)):
                if not a.reemplazar:
                    print(f"La base {a.nombre} ya existe. Para borrarla y crearla de nuevo usa --reemplazar.")
                    return 1
                cur.execute(f"DROP DATABASE `{a.nombre}`")
                print(f"  OK se borró la base {a.nombre} anterior")
            for archivo in sorted(CARPETA.glob("[0-9][0-9]_*.sql")):
                for s in partir_sql(archivo.read_text(encoding="utf-8")):
                    cur.execute(para_base(s, a.nombre))
                print(f"  OK {archivo.name}")
            if a.app_usuario:
                cur.execute(f"GRANT SELECT, INSERT, UPDATE, DELETE ON `{a.nombre}`.* TO %s@'localhost'",
                            (a.app_usuario,))
                print(f"  OK permisos para {a.app_usuario}")
    finally:
        con.close()
    print(f"\nListo: base {a.nombre}. Ahora carga datos falsos con:  python scripts/datos_prueba.py")
    print("(con DATABASE_URL apuntando a esa base; ver backend/README.md → Entorno de pruebas)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
