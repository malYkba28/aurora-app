# Subir el backend de Aurora a la nube

Esta guía sirve con cualquier proveedor que corra **contenedores Docker** y ofrezca **MySQL administrado**.
Elegir el proveedor queda pendiente (RNF09: en México o lo más cerca posible, con certificaciones de
seguridad). [No verificado] Revisa en cada proveedor qué regiones tiene hoy y sus precios.

## Lo que ya está listo en el código

| Pieza | Dónde |
|---|---|
| Imagen del backend (no corre como root, revisa su salud sola) | `backend/Dockerfile` |
| Plantilla de configuración de producción | `backend/.env.produccion.example` |
| Prueba local de "producción" (backend + MySQL en contenedores) | `docker-compose.yml` (raíz) |
| Revisión al arrancar: con `ENTORNO=produccion` el servidor **no arranca** si falta algo importante | `app/config.py` → `problemas_de_produccion` |
| Encabezados de seguridad (HTTPS obligatorio, sin caché de datos personales) | `app/main.py` |
| `/salud` revisa también la base de datos (el proveedor la usa para saber si el servidor está vivo) | `app/main.py` |
| Sin documentación pública (`/docs`) en producción | `app/main.py` |
| Límite de intentos de inicio de sesión con la IP real del usuario detrás del proxy | `--proxy-headers` en el Dockerfile |

### Qué revisa el servidor antes de arrancar en producción
- `REQUERIR_INE=true` y `REQUERIR_CUESTIONARIO=true`.
- Línea de crisis con nombre y número oficial (`LINEA_CRISIS_NOMBRE`, `LINEA_CRISIS_TELEFONO`).
- `CORS_ORIGENES` solo con dominios `https://` reales.
- La base no es de pruebas y no se usa el usuario `root`.

Si algo falta, el servidor se detiene y dice qué es. Para un servidor de **pruebas** en la nube usa
`ENTORNO=pruebas` con una base `aurora_pruebas`.

## Pasos (cuando elijas proveedor)

1. **Base de datos.** Crea un MySQL administrado (8.4 o más nuevo), con respaldos automáticos diarios activados.
   Crea la base `aurora` y un usuario `aurora_app` con permisos solo sobre esa base.
2. **Migraciones.** Desde MySQL Workbench conectado a esa base, corre `database/01_…` a la última, en orden.
   Después carga los cuestionarios oficiales con `scripts/cargar_cuestionario.py`.
3. **Claves nuevas.** Genera un `JWT_SECRET` y una `DATA_ENCRYPTION_KEY` nuevos (comandos en
   `.env.produccion.example`). **Guarda una copia de la llave de cifrado fuera del servidor**: si se pierde,
   los datos cifrados ya no se pueden leer.
4. **Contenedor.** Sube la imagen (`docker build -t aurora-backend backend`) o conecta el repositorio de GitHub
   al proveedor para que la construya. Carga cada valor de `.env.produccion.example` como **variable secreta**
   del proveedor (no subas el archivo).
5. **Dominio y HTTPS.** Apunta un dominio (por ejemplo `api.tu-dominio.mx`) al servicio y activa HTTPS en el
   proveedor. El contenedor solo debe ser accesible a través de ese proxy HTTPS.
6. **Revisa** `https://api.tu-dominio.mx/salud` → `{"estado":"ok","base_de_datos":"ok"}`.
7. **App.** Compila la app apuntando al servidor:
   `flutter build apk --dart-define=API_URL=https://api.tu-dominio.mx`
   (y `flutter build web --dart-define=API_URL=…` para la versión web, cuyo dominio va en `CORS_ORIGENES`).
8. **Administrador.** Regístrate en la app y corre `python scripts/hacer_admin.py tu_correo` con las variables
   de producción (o desde la consola del proveedor).

## Probar la versión de producción en tu laptop (opcional, con Docker Desktop)

1. En la raíz del proyecto crea un archivo `.env` con:
   ```
   MYSQL_ROOT_PASSWORD=una-contraseña
   MYSQL_APP_PASSWORD=otra-contraseña
   ```
2. Copia `backend/.env.produccion.example` como `backend/.env.compose`, pon `ENTORNO=pruebas` y tus claves.
3. `docker compose up --build` y abre `http://127.0.0.1:8000/salud`.

Estos archivos `.env` no se suben a GitHub.

## Antes de abrir al público (lista)
- [ ] Proveedor elegido (región, certificaciones, contrato y aviso de privacidad revisados).
- [ ] Respaldos automáticos de MySQL y una prueba de restauración.
- [ ] Llave de cifrado guardada en un lugar seguro fuera del servidor.
- [ ] Línea de crisis oficial confirmada.
- [ ] Verificación de INE y cuestionarios oficiales cargados.
- [ ] Textos legales revisados.
