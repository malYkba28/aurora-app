"""Notificaciones dentro de la app. El envío al celular (push) se conecta después con un proveedor."""

from sqlalchemy.orm import Session

from .models import Notificacion
from .security import ahora_utc


def notificar(db: Session, usuario_id: int, tipo: str, titulo: str, cuerpo: str) -> None:
    """Se agrega a la sesión; quien llama hace el commit. Nunca lleva datos clínicos en el texto."""
    db.add(Notificacion(usuario_id=usuario_id, tipo=tipo, titulo=titulo[:150], cuerpo=cuerpo[:500],
                        creado_en=ahora_utc()))
