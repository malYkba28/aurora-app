-- Aurora · migración 05 · Etapa 2: psicólogos, agenda y citas
-- Correr en MySQL Workbench sobre la base "aurora", después de 01 a 04. Se puede correr más de una vez.
-- Las horas se guardan en UTC; la disponibilidad semanal se guarda en hora local de Nayarit.

USE aurora;

-- Perfil profesional (RF03, RF11, RF50). Se aprueba a mano mientras no haya verificación automática de cédula.
CREATE TABLE IF NOT EXISTS psicologos (
  id                    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id            BIGINT UNSIGNED NOT NULL,
  cedula                VARCHAR(20)  NOT NULL,
  especialidad          VARCHAR(80)  NOT NULL,
  descripcion           TEXT         NULL,
  precio_mxn            DECIMAL(8,2) NOT NULL,
  modalidad             ENUM('presencial','videollamada','ambas') NOT NULL,
  direccion_consultorio VARCHAR(255) NULL COMMENT 'Pública en el directorio si da citas presenciales',
  municipio             VARCHAR(80)  NULL,
  duracion_cita_min     SMALLINT UNSIGNED NOT NULL DEFAULT 50,
  estado                ENUM('pendiente','aprobado','rechazado','suspendido') NOT NULL DEFAULT 'pendiente',
  motivo_rechazo        VARCHAR(255) NULL,
  datos_bancarios       VARBINARY(512) NULL COMMENT '[cifrado] para los pagos mensuales (RF48)',
  creado_en             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_psi_usuario (usuario_id),
  UNIQUE KEY uq_psi_cedula (cedula),
  KEY ix_psi_directorio (estado, especialidad),
  CONSTRAINT fk_psi_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Horario semanal (RF13). dia_semana: 0 = lunes … 6 = domingo. Hora local de Nayarit.
CREATE TABLE IF NOT EXISTS disponibilidad (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  psicologo_id  BIGINT UNSIGNED NOT NULL,
  dia_semana    TINYINT UNSIGNED NOT NULL,
  hora_inicio   TIME NOT NULL,
  hora_fin      TIME NOT NULL,
  KEY ix_disp_psi (psicologo_id, dia_semana),
  CONSTRAINT fk_disp_psi FOREIGN KEY (psicologo_id) REFERENCES psicologos(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS dias_bloqueados (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  psicologo_id  BIGINT UNSIGNED NOT NULL,
  fecha_inicio  DATE NOT NULL,
  fecha_fin     DATE NOT NULL,
  motivo        VARCHAR(120) NULL,
  KEY ix_bloq_psi (psicologo_id, fecha_inicio),
  CONSTRAINT fk_bloq_psi FOREIGN KEY (psicologo_id) REFERENCES psicologos(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Relación psicólogo-paciente (RF49) y permisos del paciente (RF06, RF10)
CREATE TABLE IF NOT EXISTS relacion_paciente (
  id              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id      BIGINT UNSIGNED NOT NULL,
  psicologo_id    BIGINT UNSIGNED NOT NULL,
  estado          ENUM('pendiente','activa','rechazada','terminada') NOT NULL DEFAULT 'pendiente',
  razon_rechazo   ENUM('agenda_llena','fuera_especialidad','conflicto_interes','otra') NULL,
  explicacion     VARCHAR(255) NULL,
  permiso_animo   BOOLEAN NOT NULL DEFAULT FALSE,
  permiso_chats   BOOLEAN NOT NULL DEFAULT FALSE,
  creado_en       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_rel (usuario_id, psicologo_id),
  KEY ix_rel_psi (psicologo_id, estado),
  CONSTRAINT fk_rel_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE,
  CONSTRAINT fk_rel_psi FOREIGN KEY (psicologo_id) REFERENCES psicologos(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Citas (RF12, RF13, RF30, RF44). El pago se conecta cuando se elija la pasarela.
CREATE TABLE IF NOT EXISTS citas (
  id              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id      BIGINT UNSIGNED NOT NULL,
  psicologo_id    BIGINT UNSIGNED NOT NULL,
  inicio          DATETIME NOT NULL COMMENT 'UTC',
  fin             DATETIME NOT NULL COMMENT 'UTC',
  modalidad       ENUM('presencial','videollamada') NOT NULL,
  estado          ENUM('agendada','cancelada','completada','no_se_presento') NOT NULL DEFAULT 'agendada',
  cancelada_por   ENUM('usuario','psicologo') NULL,
  cancelada_en    DATETIME NULL,
  precio_mxn      DECIMAL(8,2) NOT NULL,
  pago_estado     ENUM('sin_pago','pendiente','pagado','reembolsado') NOT NULL DEFAULT 'sin_pago',
  creado_en       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY ix_cita_psi (psicologo_id, inicio),
  KEY ix_cita_usuario (usuario_id, inicio),
  CONSTRAINT fk_cita_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE,
  CONSTRAINT fk_cita_psi FOREIGN KEY (psicologo_id) REFERENCES psicologos(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Calificaciones (RF27): una por cita completada
CREATE TABLE IF NOT EXISTS calificaciones (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  cita_id     BIGINT UNSIGNED NOT NULL,
  estrellas   TINYINT UNSIGNED NOT NULL,
  comentario  VARCHAR(500) NULL,
  creado_en   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_calif_cita (cita_id),
  CONSTRAINT fk_calif_cita FOREIGN KEY (cita_id) REFERENCES citas(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Notas de sesión del psicólogo (RF28), cifradas
CREATE TABLE IF NOT EXISTS notas_sesion (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  cita_id       BIGINT UNSIGNED NOT NULL,
  psicologo_id  BIGINT UNSIGNED NOT NULL,
  texto         VARBINARY(16384) NOT NULL COMMENT '[cifrado]',
  creado_en     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_nota_cita (cita_id),
  CONSTRAINT fk_nota_cita FOREIGN KEY (cita_id) REFERENCES citas(id) ON DELETE CASCADE,
  CONSTRAINT fk_nota_psi FOREIGN KEY (psicologo_id) REFERENCES psicologos(id) ON DELETE CASCADE
) ENGINE=InnoDB;
