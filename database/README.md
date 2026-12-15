# Base de datos de Aurora

## Archivos

| Archivo | Qué hace |
|---|---|
| `01_esquema_etapa1.sql` | Crea la base `aurora` con las 20 tablas de la etapa 1 |

## Cómo cargarla en tu computadora (MySQL Workbench)

1. Abre **MySQL Workbench** y entra a tu conexión local con la contraseña de root.
2. Menú **File → Open SQL Script…** y elige `database/01_esquema_etapa1.sql`.
3. Da clic en el **rayo** (Execute) para ejecutar todo el script.
4. En el panel izquierdo (**Schemas**), da clic en el botón de recargar: debe aparecer la base **aurora** con sus tablas.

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
- **Borrar cuenta (RF26):** al borrar un usuario, se borran en cascada todos sus datos. La `bitacora_accesos` se conserva porque solo guarda ids, no datos personales.
- **Preguntas de los cuestionarios:** no vienen en el script. Se cargarán desde las versiones oficiales en español (NIMH y phqscreeners.com).
- **Psicólogos:** `alertas_destinos.psicologo_id` se enlazará a la tabla `psicologos` en la etapa 2.

## Probado

El script se probó en MySQL 8.0: crea las 20 tablas, rechaza datos inválidos (ánimo fuera de 1–5, usuario sin correo ni teléfono, usuario inexistente) y al borrar una cuenta elimina en cascada sus mensajes, alertas y registros de ánimo.
