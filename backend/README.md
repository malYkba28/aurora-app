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
| `POST /animo` | Registra el ánimo (1 muy mal … 5 muy bien) con nota opcional |
| `GET /animo` · `GET /animo/resumen` | Historial y promedio de los últimos días |
| `GET/POST /contactos` · `PUT/DELETE /contactos/{id}` | Contactos de confianza (máximo 5) |
| `POST /chat/conversaciones` · `GET /chat/conversaciones` | Crea o lista conversaciones con Rayito |
| `GET /chat/conversaciones/{id}/mensajes` | Mensajes de una conversación |
| `POST /chat/conversaciones/{id}/mensajes` | Envía un mensaje a Rayito y recibe su respuesta + qué mostrar |
| `POST /chat/mensajes/{id}/aviso` | Riesgo moderado: el usuario acepta o no que se avise a un psicólogo |
| `POST /emergencia` | Botón de emergencia: registra la alerta con ubicación (requiere `confirmado: true`) |
| `POST /emergencia/{id}/contactos` | Después de la emergencia: avisar o no a los contactos de confianza |
| `GET /emergencia/datos-sin-conexion` | Línea de crisis, contactos y texto del SMS para usar el botón sin internet |
| `GET /cuenta/estado` | Qué paso del registro falta (tutor, INE, términos, cuestionario, avatar) |
| `GET/PUT /cuenta/tutor` | Datos y permiso del tutor (solo 16 y 17 años) |
| `POST /cuenta/aceptar-terminos` | Aceptar términos y aviso de privacidad |
| `GET /avatar` · `PUT /avatar` | Ver o guardar el avatar (2D en la etapa 1) |
| `GET /cuenta/uso` | Mensajes usados y restantes hoy |
| `DELETE /cuenta` | Borrar la cuenta (pide contraseña y escribir "BORRAR"); las alertas quedan anónimas |
| `POST /chat/mensajes/{id}/reporte` | Reportar una respuesta de Rayito (RF38) |
| `POST /psicologos/solicitud` | Pedir ser psicólogo (queda pendiente de aprobación) |
| `GET/PUT /psicologos/yo` | Mi perfil de psicólogo |
| `GET/PUT /psicologos/yo/disponibilidad` | Mi horario semanal (hora de Nayarit) |
| `GET/POST/DELETE /psicologos/yo/bloqueos` | Días que no doy citas |
| `GET /psicologos` | Directorio de psicólogos aprobados, con filtros |
| `GET /psicologos/{id}` y `/psicologos/{id}/horarios` | Perfil público y horarios libres |
| `GET /admin/psicologos`, `POST /admin/psicologos/{id}/decision` | Solo admin: aprobar o rechazar psicólogos |
| `POST /citas`, `GET /citas?como=paciente\|psicologo` | Agendar y ver citas |
| `POST /citas/{id}/cancelar`, `/reprogramar`, `/cerrar`, `/calificar` | Cancelar (reembolso hasta 1 h antes), reprogramar, cerrar y calificar |
| `GET/PUT /citas/{id}/nota` | Nota de sesión cifrada (solo el psicólogo) |
| `GET /psicologos/yo/pacientes`, `POST .../{id}/respuesta` | Pacientes y aceptar o rechazar a uno nuevo |
| `PUT /psicologos/{id}/permisos`, `GET /psicologos/yo/pacientes/{id}/animo` | Permiso del paciente para compartir su ánimo |
| `GET /psicologos/yo/alertas` | Alertas de pacientes activos |
| `GET /juegos/estado`, `POST /juegos/partidas` | Soles, minutos de juego (límite 30, la respiración no cuenta) y nivel del jardín |
| `GET /logros`, `GET /soles/movimientos` | Logros y movimientos de Soles |
| `GET /tienda`, `POST /tienda/{codigo}/comprar`, `PUT /tienda/equipar` | Accesorios del avatar con Soles |
| `GET/POST /gratitud`, `DELETE /gratitud/{id}` | Frasco de gratitud (cifrado) |
| `GET /chats-psicologo`, `PUT .../{id}/aceptar`, `GET/POST .../{id}/mensajes` | Chat psicólogo-paciente: se abre si los dos aceptan (RF29) |
| `PUT .../{id}/permiso-rayito`, `GET .../{id}/rayito` | El paciente permite que su psicólogo lea sus chats con Rayito (RF10) |
| `GET /notificaciones`, `POST /notificaciones/leer` | Avisos dentro de la app (citas, mensajes, aprobación) |
| `GET /admin/reportes-rayito`, `GET /admin/mensajes-marcados` | Solo admin: revisar respuestas reportadas y mensajes marcados |
| `GET /psicologos/{id}/sugerencias` | Otros psicólogos para quien fue rechazado (RF49) |
| `GET /admin/rechazos` | Solo admin: psicólogos que rechazan de más (RF49) |
| `GET /cuenta/mis-datos` | Todo lo que Aurora guarda del usuario, descifrado; queda en la bitácora |
| `GET /eventos/actual` | Evento de temporada activo (accesorio exclusivo en la tienda mientras dura) |
| `GET /ayuda/preguntas`, `GET/POST /soporte` | Preguntas frecuentes y mensajes a soporte (RF47) |
| `GET /admin/soporte`, `POST /admin/soporte/{id}/respuesta` | Solo admin: responder mensajes de soporte |
| `GET /cuestionarios/inicial` | Preguntas del PHQ-9/ASQ y del GAD-7 (503 hasta cargar los textos oficiales) |
| `POST /cuestionarios/{codigo}/respuestas` | Contestar un cuestionario; responde qué sigue (continuar, preguntas complementarias o emergencia) |
| `GET /cuestionarios/complementarias` | Las 7 preguntas complementarias de seguridad |
| `POST /cuestionarios/aplicaciones/{id}/aviso` | Riesgo moderado en las complementarias: avisar o no a un psicólogo |

Seguridad:
- Las contraseñas se guardan con **Argon2id**, nunca en texto.
- Inicio de sesión con **token de acceso** (15 minutos) + **token de renovación** (30 días). De este último solo se guarda su hash en la tabla `sesiones`.
- Si el correo no existe o la contraseña está mal, el mensaje es el mismo, para no revelar qué cuentas existen.
- Las conversaciones, las notas de ánimo y los contactos se guardan **cifrados con AES-256-GCM** (`DATA_ENCRYPTION_KEY`). En MySQL no se pueden leer.
- Cada usuario solo puede ver y modificar sus propios datos.

## Cómo funciona el chat con Rayito
1. Cada mensaje se **clasifica** primero con Claude Haiku. Si detecta posible riesgo, **Claude Sonnet** lo confirma.
2. Según el nivel (criterios del documento "Criterios de riesgo Aurora"):
   - **Sin riesgo:** conversación normal.
   - **Moderado:** la respuesta trae `preguntar_aviso_psicologo: true`; la app pregunta y manda la decisión a `/chat/mensajes/{id}/aviso`. También muestra la línea de crisis y sugiere cita.
   - **Muy alto:** se crea una **alerta automática** y la app muestra el botón de emergencia y la línea de crisis.
   - Si la clasificación falla, por seguridad se trata como **moderado**.
3. Rayito responde con Claude Haiku, ajustando el tono al nivel de riesgo y a si el usuario tiene 16–17 años.
4. Límite de **20 mensajes gratis al día**. Si hay riesgo, Rayito responde aunque se haya llegado al límite.

## Cuestionario inicial
- **Textos oficiales:** no se escriben de memoria. Copia `database/cuestionarios/PHQ9_ASQ.plantilla.json` como `PHQ9_ASQ.json`, pega los textos oficiales en español y cárgalo:
  `python scripts/cargar_cuestionario.py ../database/cuestionarios/PHQ9_ASQ.json` (igual con `GAD7`). El script no carga nada si queda algún `PEGAR_...`.
- **Al usuario no se le muestra el puntaje.** Se guarda y Rayito lo usa como contexto orientativo (RF05).
- **Mapeo aprobado:** positivo agudo → alerta automática y pantalla de emergencia; positivo no agudo → preguntas complementarias; negativo → continuar.
- **Preguntas complementarias** (migración 03): texto propio de Aurora. La pregunta "¿Alguna vez lo has intentado? ¿Fue en los últimos meses?" se separó en dos para contestar sí/no a cada parte.
- **Reglas que falta confirmar con el equipo clínico** (se aplica "ante la duda, el nivel más alto"): plan sin intención → muy alto; intento en los últimos meses → muy alto; intento alguna vez sin nada más → moderado.

## Botón de emergencia
- No depende de la IA: funciona aunque el chat falle (RNF03).
- La **llamada** a la línea de crisis la hace la app desde el celular; el backend solo registra la alerta y la ubicación (cifrada).
- Sin internet (RF35), la app usa los datos de `/emergencia/datos-sin-conexion`, guardados con anticipación, para llamar y mandar el SMS desde el propio celular.

**Pendiente (no hecho todavía):**
- El **envío real** de las alertas (llamada a la línea de crisis, aviso a autoridades o psicólogo). Por ahora la alerta se guarda con estado `creada` y destinos `pendiente`. Depende del convenio con la línea de crisis y del directorio de psicólogos (etapa 2).
- El número oficial de la **línea de crisis** (`LINEA_CRISIS_TELEFONO`).
- La aprobación final de los criterios de riesgo y del tono de Rayito por un **psicólogo con cédula**.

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
- `DATA_ENCRYPTION_KEY`: genera una con
  `python -c "import os,base64; print(base64.urlsafe_b64encode(os.urandom(32)).decode())"`
  y **guárdala en un lugar seguro**: si se pierde, los datos cifrados ya no se pueden leer.
- `ANTHROPIC_API_KEY`: tu clave de la API de Claude (opcional; sin ella el chat responde 503).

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
Las pruebas usan una base temporal en memoria y una IA falsa: no tocan tu MySQL ni gastan saldo de la API.

## Hacerte administrador

Regístrate en la app con tu correo y luego, en la carpeta `backend` con el entorno activo:

```
python scripts/hacer_admin.py tu_correo@ejemplo.com
```

## Entorno de pruebas con datos falsos (RNF10)

Una base **separada** (`aurora_pruebas`) con cuentas y datos inventados, para probar sin tocar datos reales.

1. Crea la base con todas las migraciones (te pide la contraseña de `root` de MySQL):
   ```powershell
   python scripts/crear_base_pruebas.py
   ```
   Si ya existía y la quieres desde cero: `python scripts/crear_base_pruebas.py --reemplazar`.
2. Copia tu `.env` a **`.env.pruebas`** y cambia solo el final de `DATABASE_URL`: `/aurora` → `/aurora_pruebas`.
   Pon también `REQUERIR_INE=false` y `REQUERIR_CUESTIONARIO=false`. (`.env.pruebas` no se sube a GitHub.)
3. Llena la base con datos falsos:
   ```powershell
   $env:AURORA_ENV_FILE=".env.pruebas"
   python scripts/datos_prueba.py
   ```
   Crea `admin@prueba.aurora`, 6 psicólogos (`psi1@…` a `psi6@…`, el 6 sin aprobar) y 20 usuarios
   (`usuario01@…` a `usuario20@…`) con ánimo, chats, contactos, juegos y citas. Contraseña de todas: `Prueba1234`.
   Para borrarlos: `python scripts/datos_prueba.py --borrar`.
4. Arranca el backend con esa base (en la misma ventana de PowerShell):
   ```powershell
   $env:AURORA_ENV_FILE=".env.pruebas"
   uvicorn app.main:app --reload
   ```
   Para volver a tu base normal, cierra la ventana o escribe `Remove-Item Env:AURORA_ENV_FILE`.

Por seguridad, `datos_prueba.py` se niega a correr si el nombre de la base no contiene "prueba" o "test".

## Subir a la nube

Ver **[DESPLIEGUE.md](DESPLIEGUE.md)**: imagen Docker, configuración de producción y lista antes de abrir al público.
