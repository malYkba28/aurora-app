"""Da el rol de administrador a una cuenta ya registrada (RF40). Solo el desarrollador debe usarlo.

Uso (desde la carpeta backend, con el entorno .venv activo):
    python scripts/hacer_admin.py tu_correo@ejemplo.com
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from sqlalchemy import select  # noqa: E402
from sqlalchemy.orm import Session  # noqa: E402

from app.db import get_engine  # noqa: E402
from app.models import Usuario  # noqa: E402


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 1
    correo = sys.argv[1].strip().lower()
    with Session(get_engine()) as db:
        u = db.scalars(select(Usuario).where(Usuario.correo == correo)).first()
        if u is None:
            print(f"No existe una cuenta con el correo {correo}. Primero regístrate en la app.")
            return 1
        if u.rol == "admin":
            print(f"{correo} ya es administrador.")
            return 0
        u.rol = "admin"
        db.commit()
        print(f"Listo: {correo} ahora es administrador. Cierra sesión y vuelve a entrar en la app.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
