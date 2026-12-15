-- =====================================================================
-- Aurora — Migración 03: opciones de respuesta y preguntas complementarias
--
-- 1. Agrega la columna "opciones" a preguntas (textos de las opciones de
--    respuesta, que también deben venir de la versión oficial).
-- 2. Registra las PREGUNTAS COMPLEMENTARIAS: texto propio de Aurora
--    (documento "Criterios de riesgo Aurora (borrador)"), revisado por el
--    egresado de psicología. FALTA la aprobación del psicólogo con cédula.
--    La pregunta "¿Alguna vez lo has intentado? ¿Fue en los últimos meses?"
--    se separó en dos (5 y 6) para poder contestar sí/no a cada parte.
--
-- Ejecutar DESPUÉS de 02_alertas_anonimas.sql.
-- =====================================================================

USE aurora;

ALTER TABLE preguntas
  ADD COLUMN opciones JSON NULL COMMENT 'Textos de las opciones de respuesta (versión oficial)';

INSERT INTO cuestionarios (codigo, nombre, version, idioma, fuente) VALUES
  ('COMPLEMENTARIAS', 'Preguntas complementarias de seguridad', 'borrador-1', 'es-MX',
   'Criterios de riesgo Aurora (borrador), revisado por el egresado de psicología');

SET @c = LAST_INSERT_ID();

INSERT INTO preguntas (cuestionario_id, orden, texto, tipo_respuesta, es_tamizaje_riesgo, es_agudeza) VALUES
  (@c, 1, 'En las últimas dos semanas, ¿has pensado que estarías mejor muerto o has querido hacerte daño?', 'si_no', TRUE, FALSE),
  (@c, 2, '¿Has tenido pensamientos de quitarte la vida?', 'si_no', TRUE, FALSE),
  (@c, 3, '¿Has pensado en cómo lo harías?', 'si_no', TRUE, FALSE),
  (@c, 4, '¿Tienes la intención de hacerlo?', 'si_no', TRUE, FALSE),
  (@c, 5, '¿Alguna vez lo has intentado?', 'si_no', TRUE, FALSE),
  (@c, 6, '¿Fue en los últimos meses?', 'si_no', TRUE, FALSE),
  (@c, 7, 'En este momento, ¿estás pensando en hacerte daño?', 'si_no', TRUE, TRUE);
