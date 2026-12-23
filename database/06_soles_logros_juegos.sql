-- Aurora · migración 06 · Etapa 3: Soles, logros, minijuegos, accesorios y frasco de gratitud
-- Correr en MySQL Workbench sobre la base "aurora", después de 01 a 05. Se puede correr más de una vez.
-- Los catálogos (logros, accesorios y juegos) viven en el código del backend.

USE aurora;

-- Moneda virtual (RF45). El saldo es la suma de los movimientos.
CREATE TABLE IF NOT EXISTS movimientos_soles (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id  BIGINT UNSIGNED NOT NULL,
  cantidad    INT NOT NULL COMMENT 'Positivo = gana, negativo = gasta',
  motivo      VARCHAR(60) NOT NULL,
  referencia  VARCHAR(60) NULL,
  creado_en   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY ix_soles_usuario (usuario_id, creado_en),
  CONSTRAINT fk_soles_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Partidas de minijuegos (RF18, RF46)
CREATE TABLE IF NOT EXISTS partidas (
  id             BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id     BIGINT UNSIGNED NOT NULL,
  juego          VARCHAR(30) NOT NULL,
  segundos       INT UNSIGNED NOT NULL,
  soles_ganados  INT NOT NULL DEFAULT 0,
  creado_en      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY ix_partidas_usuario (usuario_id, juego, creado_en),
  CONSTRAINT fk_partidas_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Logros obtenidos
CREATE TABLE IF NOT EXISTS logros_usuario (
  id           BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id   BIGINT UNSIGNED NOT NULL,
  codigo       VARCHAR(40) NOT NULL,
  obtenido_en  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_logro (usuario_id, codigo),
  CONSTRAINT fk_logros_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Accesorios del avatar que tiene cada usuario (RF19)
CREATE TABLE IF NOT EXISTS inventario (
  id           BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id   BIGINT UNSIGNED NOT NULL,
  cosmetico    VARCHAR(40) NOT NULL,
  como         ENUM('soles','logro','evento','pago') NOT NULL,
  obtenido_en  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_inventario (usuario_id, cosmetico),
  CONSTRAINT fk_inv_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Frasco de gratitud (RF18 #6), cifrado
CREATE TABLE IF NOT EXISTS gratitud (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id  BIGINT UNSIGNED NOT NULL,
  texto       VARBINARY(1024) NOT NULL COMMENT '[cifrado]',
  creado_en   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY ix_gratitud_usuario (usuario_id, creado_en),
  CONSTRAINT fk_grat_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;
