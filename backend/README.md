# Backend de Aurora (Python + FastAPI)

## Qué hace por ahora

| Ruta | Para qué |
|---|---|
| `GET /salud` | Comprueba que el servidor está encendido |
| `POST /auth/registro` | Crea una cuenta (edad mínima 16 años; correo o teléfono) |
| `POST /auth/login` | Inicia sesión con correo o teléfono y contraseña |
| `POST /auth/refresh` | Renueva la sesión (el token anterior deja de servir) |
| `POST /auth/logout` | Cierra la sesión |
| `GET /auth/yo` | Devuelve los datos del usuario que inició sesión |

Seguridad:
- Las contraseñas se guardan con **Argon2id**, nunca en texto.
- Inicio de sesión con **token de acceso** (15 minutos) + **token de renovación** (30 días). De este último solo se guarda su hash en la tabla `sesiones`.
- Si el correo no existe o la contraseña está mal, el mensaje es el mismo, para no revelar qué cuentas existen.

## Cómo correrlo en tu laptop (Windows)

### 1. Crear el usuario de MySQL para la app (una sola vez)
La app no debe conectarse como `root`. En **MySQL Workbench**, en una pestaña de consultas, ejecuta esto cambiando `ELIGE_UNA_CONTRASEÑA`:

```sql
CREATE USER 'aurora_app'@'localhost' IDENTIFIED BY 'ELIGE_UNA_CONTRASEÑA';
GRANT SELECT, INSERT, UPDATE, DELETE ON aurora.* TO 'aurora_app'@'localhost';
```

### 2. Preparar Python (una sola vez)
En PowerShell:
```powershell
cd C:\dev\aurora-app\backend
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```
> Si PowerShell no deja activar el entorno, ejecuta primero:
> `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`

### 3. Crear el archivo `.env` (una sola vez)
```powershell
copy .env.example .env
python -c "import secrets; print(secrets.token_urlsafe(48))"
```
Abre `.env` en VS Code y llena:
- `DATABASE_URL`: cambia `TU_CONTRASEÑA` por la del paso 1.
- `JWT_SECRET`: pega la clave que imprimió el comando.

### 4. Arrancar el servidor
```powershell
.venv\Scripts\Activate.ps1
uvicorn app.main:app --reload
```
Abre **http://127.0.0.1:8000/docs**: ahí puedes probar cada ruta desde el navegador.

### 5. Correr las pruebas automáticas
```powershell
pytest
```
Las pruebas usan una base temporal en memoria; no tocan tu MySQL.
