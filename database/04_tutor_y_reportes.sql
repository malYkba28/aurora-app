-- Aurora · migración 04
-- Reportes de respuestas de Rayito (RF38). La tabla "tutores" ya existe desde la migración 01.
-- Correr en MySQL Workbench sobre la base "aurora", después de 01, 02 y 03.

USE aurora;

CREATE TABLE IF NOT EXISTS reportes_respuestas (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  mensaje_id  BIGINT UNSIGNED NOT NULL COMMENT 'Respuesta de Rayito que el usuario marcó',
  motivo      ENUM('no_ayudo','incorrecta','riesgosa','otra') NOT NULL,
  comentario  VARBINARY(2048) NULL COMMENT '[cifrado]',
  revisado    BOOLEAN NOT NULL DEFAULT FALSE,
  creado_en   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_reporte_mensaje (mensaje_id),
  KEY ix_reporte_revisado (revisado, creado_en),
  CONSTRAINT fk_rep_mensaje FOREIGN KEY (mensaje_id) REFERENCES mensajes_ia(id) ON DELETE CASCADE
) ENGINE=InnoDB;
