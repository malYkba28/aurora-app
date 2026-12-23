# Base de datos de Aurora

## Archivos

| Archivo | Qué hace |
|---|---|
| `01_esquema_etapa1.sql` | Crea la base `aurora` con las 20 tablas de la etapa 1 |
| `02_alertas_anonimas.sql` | Al borrar una cuenta, conserva sus alertas de emergencia de forma anónima |
| `03_cuestionarios.sql` | Columna de opciones de respuesta y las 7 preguntas complementarias de seguridad |
| `04_tutor_y_reportes.sql` | Tabla de reportes de respuestas de Rayito (RF38) |
| `05_psicologos_y_citas.sql` | Etapa 2: psicólogos, horarios, días bloqueados, pacientes, citas, calificaciones y notas |
| `06_soles_logros_juegos.sql` | Etapa 3: Soles, partidas, logros, accesorios y frasco de gratitud |
| `07_chat_psicologo_notificaciones.sql` | Chat psicólogo-paciente, mensajes marcados y más tipos de notificación |
| `08_soporte.sql` | Ayuda y soporte: mensajes de los usuarios y respuestas |
| `09_intentos_login.sql` | Límite de intentos fallidos de inicio de sesión |
| `cuestionarios/*.plantilla.json` | Plantillas para pegar los textos oficiales del PHQ-9/ASQ y GAD-7 (se cargan con `backend/scripts/cargar_cuestionario.py`) |

## Cómo cargarla en tu computadora (MySQL Workbench)

1. Abre **MySQL Workbench** y entra a tu conexión local con la contraseña de root.
2. Menú **File → Open SQL Script…** y elige `database/01_esquema_etapa1.sql`.
3. Da clic en el **rayo** (Execute) para ejecutar todo el script.
4. Repite con cada archivo siguiente, **en orden** (`02_...`, `03_...`, `04_...`, `05_...`, `06_...`, `07_...`, `08_...`, `09_...`).
5. En el panel izquierdo (**Schemas**), da clic en el botón de recargar: debe aparecer la base **aurora** con sus tablas.

> El script está pensado para correrse **una sola vez** sobre una base vacía. Si necesitas empezar de cero, primero ejecuta `DROP DATABASE aurora;` (borra todo lo que haya en ella).

## Tablas de la etapa 1

- **Cuentas:** `usuarios`, `cuentas_externas` (Google/Apple), `sesiones`, `codigos_verificacion`, `verificaciones_ine`, `tutores`, `contactos_confianza`, `avatares`
- **Cuestionario inicial:** `cuestionarios`, `preguntas`, `aplicaciones_cuestionario`, `respuestas_cuestionario`
- **Ánimo:** `registros_animo`
- **Chat y alertas:** `conversaciones`, `mensajes_ia`, `alertas`, `alertas_destinos`, `uso_diario`
- **Otros:** `notificaciones`, `bitacora_accesos`

## Decisiones de diseño

- **Cifrado:** las columnas marcadas `[cifrado]` (conversaciones, notas de ánimo, ubicación, datos de contactos y tutor) las cifra el backend antes de guardarlas. MySQL nunca ve ese texto en claro.
- **INE:** solo se guarda el resultado de la verificación, nunca la foto.
- **Borrar cuenta (RF26):** al borrar un usuario, se borran en cascada todos sus datos personales. Se conservan, sin datos personales:
  - `bitacora_accesos` (solo guarda ids).
  - `alertas` y `alertas_destinos`, **anonimizadas** (migración 02): sin usuario, sin ubicación, sin mensaje ni contacto. Quedan la fecha, el origen, el nivel, el tipo de riesgo y a qué tipo de destino se avisó, para estadísticas y para demostrar que la app respondió. *(Propuesta; falta confirmarlo con asesoría legal y el psicólogo con cédula.)*
- **Preguntas de los cuestionarios:** no vienen en el script. Se cargarán desde las versiones oficiales en español (NIMH y phqscreeners.com).
- **Psicólogos:** `alertas_destinos.psicologo_id` se enlazará a la tabla `psicologos` en la etapa 2.

## Probado

El script se probó en MySQL 8.0: crea las 20 tablas, rechaza datos inválidos (ánimo fuera de 1–5, usuario sin correo ni teléfono, usuario inexistente) y al borrar una cuenta elimina en cascada sus mensajes, alertas y registros de ánimo.
