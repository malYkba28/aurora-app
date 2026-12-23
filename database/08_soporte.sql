-- Aurora · migración 08 · Ayuda y soporte (RF47): el usuario escribe y el desarrollador responde.
-- Correr en MySQL Workbench después de 01 a 07. Se puede correr más de una vez.

USE aurora;

CREATE TABLE IF NOT EXISTS soporte (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id     BIGINT UNSIGNED NOT NULL,
  tema           ENUM('cuenta','citas','pagos','app','seguridad','otro') NOT NULL,
  mensaje        VARBINARY(4096) NOT NULL COMMENT '[cifrado]',
  respuesta      VARBINARY(4096) NULL COMMENT '[cifrado]',
  estado         ENUM('abierto','respondido','cerrado') NOT NULL DEFAULT 'abierto',
  respondido_en  DATETIME NULL,
  creado_en      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY ix_soporte_estado (estado, creado_en),
  KEY ix_soporte_usuario (usuario_id, creado_en),
  CONSTRAINT fk_soporte_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;
