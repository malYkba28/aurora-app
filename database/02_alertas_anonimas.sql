-- =====================================================================
-- Aurora — Migración 02: conservar un registro anónimo de las alertas
--
-- Antes: al borrar una cuenta, sus alertas se borraban por completo.
-- Ahora: la alerta se conserva SIN datos personales:
--   - se desvincula del usuario (usuario_id = NULL)
--   - se borra la ubicación
--   - se desvincula del mensaje y del cuestionario (que sí se borran)
-- Se conservan solo: fecha, origen, nivel, tipo de riesgo, estado y a
-- qué tipo de destino se avisó. Sirve para estadísticas y para poder
-- demostrar que la app respondió ante una emergencia.
--
-- (Propuesta: falta confirmarlo con asesoría legal y el psicólogo con
-- cédula.)
--
-- Ejecutar DESPUÉS de 01_esquema_etapa1.sql.
-- =====================================================================

USE aurora;

-- 1. La alerta puede quedarse sin usuario
ALTER TABLE alertas
  DROP FOREIGN KEY fk_al_usuario;

ALTER TABLE alertas
  MODIFY usuario_id BIGINT UNSIGNED NULL
    COMMENT 'NULL cuando el usuario borró su cuenta (alerta anonimizada)';

ALTER TABLE alertas
  ADD CONSTRAINT fk_al_usuario
    FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE SET NULL;

-- 2. Antes de borrar un usuario, se borra la ubicación de sus alertas
--    (el enlace a contactos, mensaje y cuestionario se quita solo,
--    porque esas filas se borran en cascada y sus llaves quedan en NULL)
DROP TRIGGER IF EXISTS trg_usuarios_anonimizar_alertas;

DELIMITER //
CREATE TRIGGER trg_usuarios_anonimizar_alertas
BEFORE DELETE ON usuarios
FOR EACH ROW
BEGIN
  UPDATE alertas
     SET ubicacion = NULL
   WHERE usuario_id = OLD.id;
END//
DELIMITER ;
