-- Aurora · migración 09 · Límite de intentos de inicio de sesión.
-- Correr en MySQL Workbench después de 01 a 08. Se puede correr más de una vez.
-- No guarda el correo ni la IP: solo su huella (SHA-256 con la clave del servidor).

USE aurora;

CREATE TABLE IF NOT EXISTS intentos_login (
  id         BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  cuenta     CHAR(64) NOT NULL COMMENT 'huella del correo o teléfono escrito',
  ip         CHAR(64) NOT NULL COMMENT 'huella de la IP',
  exito      BOOLEAN NOT NULL DEFAULT FALSE,
  creado_en  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY ix_intentos_cuenta (cuenta, creado_en),
  KEY ix_intentos_ip (ip, creado_en)
) ENGINE=InnoDB;
