-- Aurora · migración 07 · Chat psicólogo-paciente (RF29), lectura de chats con permiso (RF10)
-- y notificaciones dentro de la app. Correr en MySQL Workbench después de 01 a 06.
-- Se puede correr más de una vez.

USE aurora;

-- Ambos deben aceptar el chat (RF29)
SET @c1 := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'relacion_paciente' AND COLUMN_NAME = 'chat_paciente');
SET @sql := IF(@c1 = 0,
  'ALTER TABLE relacion_paciente ADD COLUMN chat_paciente BOOLEAN NOT NULL DEFAULT FALSE, ADD COLUMN chat_psicologo BOOLEAN NOT NULL DEFAULT FALSE',
  'SELECT 1');
PREPARE s FROM @sql; EXECUTE s; DEALLOCATE PREPARE s;

CREATE TABLE IF NOT EXISTS mensajes_psicologo (
  id           BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  relacion_id  BIGINT UNSIGNED NOT NULL,
  emisor       ENUM('paciente','psicologo') NOT NULL,
  texto        VARBINARY(4096) NOT NULL COMMENT '[cifrado]',
  marcado      BOOLEAN NOT NULL DEFAULT FALSE COMMENT 'La revisión automática lo marcó como problema',
  motivo       VARCHAR(80) NULL,
  revisado     BOOLEAN NOT NULL DEFAULT FALSE,
  leido_en     DATETIME NULL,
  creado_en    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY ix_msgpsi_rel (relacion_id, id),
  KEY ix_msgpsi_marcado (marcado, revisado),
  CONSTRAINT fk_msgpsi_rel FOREIGN KEY (relacion_id) REFERENCES relacion_paciente(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Más tipos de notificación (citas, mensajes, avisos de psicólogo)
ALTER TABLE notificaciones
  MODIFY tipo ENUM('registrar_animo','recordatorio','sistema','cita','mensaje','psicologo') NOT NULL;
