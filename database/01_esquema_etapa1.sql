-- =====================================================================
-- Aurora — Esquema de base de datos, Etapa 1
-- MySQL 9.7 LTS (probado también en MySQL 8.0)
--
-- Etapa 1 incluye: cuentas, verificación de INE, tutores, contactos de
-- confianza, avatar básico, cuestionario inicial, registro de ánimo,
-- chat con Rayito, alertas, límites de uso, notificaciones y bitácora.
--
-- Las tablas de psicólogos, citas, pagos y gamificación llegan en las
-- etapas 2 a 4 (ver docs del proyecto "Base de datos Aurora").
--
-- CIFRADO:
--   Las columnas VARBINARY/BLOB marcadas con "[cifrado]" guardan texto
--   que el backend cifra ANTES de escribirlo (AES-256-GCM). La base de
--   datos nunca recibe ese texto en claro.
-- =====================================================================

CREATE DATABASE IF NOT EXISTS aurora
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

USE aurora;

-- ---------------------------------------------------------------------
-- 1. CUENTAS
-- ---------------------------------------------------------------------

CREATE TABLE usuarios (
  id                  BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  nombre              VARCHAR(100)  NOT NULL,
  correo              VARCHAR(254)  NULL,
  telefono            VARCHAR(20)   NULL,
  contrasena_hash     VARCHAR(255)  NULL COMMENT 'Hash Argon2/bcrypt; NULL si solo entra con Google/Apple',
  fecha_nacimiento    DATE          NOT NULL,
  rol                 ENUM('usuario','psicologo','admin') NOT NULL DEFAULT 'usuario',
  dos_pasos_activo    BOOLEAN       NOT NULL DEFAULT FALSE,
  ine_verificada      BOOLEAN       NOT NULL DEFAULT FALSE,
  acepto_terminos_en  DATETIME      NULL,
  acepto_privacidad_en DATETIME     NULL,
  estado              ENUM('activo','suspendido','borrado') NOT NULL DEFAULT 'activo',
  creado_en           DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  actualizado_en      DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_usuarios_correo (correo),
  UNIQUE KEY uq_usuarios_telefono (telefono),
  CONSTRAINT chk_usuarios_contacto CHECK (correo IS NOT NULL OR telefono IS NOT NULL)
) ENGINE=InnoDB COMMENT='RF01, RF23, RF25, RF26';

-- Inicio de sesión con Google o Apple (RF23)
CREATE TABLE cuentas_externas (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id    BIGINT UNSIGNED NOT NULL,
  proveedor     ENUM('google','apple') NOT NULL,
  id_externo    VARCHAR(255) NOT NULL,
  creado_en     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_proveedor_id (proveedor, id_externo),
  CONSTRAINT fk_ce_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Sesiones abiertas (tokens de actualización; solo se guarda su hash)
CREATE TABLE sesiones (
  id               BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id       BIGINT UNSIGNED NOT NULL,
  token_hash       CHAR(64) NOT NULL COMMENT 'SHA-256 del token',
  dispositivo      VARCHAR(100) NULL,
  creado_en        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  expira_en        DATETIME NOT NULL,
  revocado_en      DATETIME NULL,
  UNIQUE KEY uq_sesiones_token (token_hash),
  KEY idx_sesiones_usuario (usuario_id),
  CONSTRAINT fk_ses_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Códigos de verificación en dos pasos / confirmación de correo o teléfono
CREATE TABLE codigos_verificacion (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id    BIGINT UNSIGNED NOT NULL,
  proposito     ENUM('dos_pasos','confirmar_correo','confirmar_telefono','recuperar_contrasena') NOT NULL,
  codigo_hash   CHAR(64) NOT NULL,
  intentos      TINYINT UNSIGNED NOT NULL DEFAULT 0,
  expira_en     DATETIME NOT NULL,
  usado_en      DATETIME NULL,
  creado_en     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_cv_usuario (usuario_id, proposito),
  CONSTRAINT fk_cv_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB COMMENT='RF23';

-- Verificación de INE: solo se guarda el RESULTADO, nunca la foto (RF02, RF24)
CREATE TABLE verificaciones_ine (
  id              BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id      BIGINT UNSIGNED NOT NULL,
  tipo            ENUM('propia','tutor') NOT NULL,
  resultado       ENUM('aprobada','rechazada','pendiente','error') NOT NULL,
  proveedor       VARCHAR(50)  NOT NULL COMMENT 'Ej. didit',
  folio_proveedor VARCHAR(100) NULL,
  creado_en       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_vi_usuario (usuario_id),
  CONSTRAINT fk_vi_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Tutor de usuarios de 16 y 17 años (RF02, RF25)
CREATE TABLE tutores (
  id                    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id            BIGINT UNSIGNED NOT NULL COMMENT 'El menor',
  nombre_tutor          VARBINARY(512) NOT NULL COMMENT '[cifrado]',
  telefono_tutor        VARBINARY(256) NULL     COMMENT '[cifrado]',
  verificacion_ine_id   BIGINT UNSIGNED NULL,
  consentimiento_dado   BOOLEAN NOT NULL DEFAULT FALSE,
  consentimiento_en     DATETIME NULL,
  creado_en             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_tutor_usuario (usuario_id),
  CONSTRAINT fk_tut_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE,
  CONSTRAINT fk_tut_ine FOREIGN KEY (verificacion_ine_id) REFERENCES verificaciones_ine(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- Contactos de confianza para el botón de emergencia (RF14, RF14b)
CREATE TABLE contactos_confianza (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id  BIGINT UNSIGNED NOT NULL,
  nombre      VARBINARY(512) NOT NULL COMMENT '[cifrado]',
  telefono    VARBINARY(256) NOT NULL COMMENT '[cifrado]',
  parentesco  VARCHAR(50) NULL,
  creado_en   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_cc_usuario (usuario_id),
  CONSTRAINT fk_cc_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Avatar básico (en la etapa 1 Rayito y el avatar son 2D; el 3D llega en la etapa 3)
CREATE TABLE avatares (
  usuario_id     BIGINT UNSIGNED PRIMARY KEY,
  tipo_base      ENUM('persona','emoji','animal','objeto') NOT NULL,
  configuracion  JSON NOT NULL COMMENT 'Colores, rasgos, etc.',
  actualizado_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_av_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB COMMENT='RF07';

-- ---------------------------------------------------------------------
-- 2. CUESTIONARIO INICIAL (RF04, RF05) — PHQ-9/ASQ combinado y GAD-7
-- ---------------------------------------------------------------------

CREATE TABLE cuestionarios (
  id           SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  codigo       VARCHAR(30)  NOT NULL COMMENT 'Ej. PHQ9_ASQ, GAD7',
  nombre       VARCHAR(150) NOT NULL,
  version      VARCHAR(30)  NOT NULL,
  idioma       VARCHAR(10)  NOT NULL DEFAULT 'es-MX',
  fuente       VARCHAR(255) NULL COMMENT 'De dónde se tomó la versión oficial',
  activo       BOOLEAN NOT NULL DEFAULT TRUE,
  UNIQUE KEY uq_cuest_codigo_version (codigo, version, idioma)
) ENGINE=InnoDB;

CREATE TABLE preguntas (
  id                SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  cuestionario_id   SMALLINT UNSIGNED NOT NULL,
  orden             TINYINT UNSIGNED NOT NULL,
  texto             TEXT NOT NULL,
  tipo_respuesta    ENUM('escala_0_3','si_no','texto') NOT NULL,
  es_tamizaje_riesgo BOOLEAN NOT NULL DEFAULT FALSE COMMENT 'TRUE en la pregunta 9 del PHQ-9 y en las del ASQ',
  es_agudeza        BOOLEAN NOT NULL DEFAULT FALSE COMMENT 'TRUE en la pregunta del ASQ sobre pensamientos actuales',
  UNIQUE KEY uq_preg_orden (cuestionario_id, orden),
  CONSTRAINT fk_preg_cuest FOREIGN KEY (cuestionario_id) REFERENCES cuestionarios(id)
) ENGINE=InnoDB;

-- Cada vez que un usuario contesta un cuestionario
CREATE TABLE aplicaciones_cuestionario (
  id                 BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id         BIGINT UNSIGNED NOT NULL,
  cuestionario_id    SMALLINT UNSIGNED NOT NULL,
  puntaje_total      SMALLINT UNSIGNED NULL,
  resultado_tamizaje ENUM('negativo','positivo_no_agudo','positivo_agudo') NULL
                     COMMENT 'Mapeo aprobado: agudo = riesgo muy alto; no agudo = preguntas complementarias + psicólogo',
  iniciado_en        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  terminado_en       DATETIME NULL,
  KEY idx_ac_usuario (usuario_id, terminado_en),
  CONSTRAINT fk_ac_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE,
  CONSTRAINT fk_ac_cuest FOREIGN KEY (cuestionario_id) REFERENCES cuestionarios(id)
) ENGINE=InnoDB;

CREATE TABLE respuestas_cuestionario (
  aplicacion_id   BIGINT UNSIGNED NOT NULL,
  pregunta_id     SMALLINT UNSIGNED NOT NULL,
  valor           TINYINT UNSIGNED NULL COMMENT '0-3 en escala; 0/1 en sí/no',
  texto           VARBINARY(4096) NULL COMMENT '[cifrado] solo para respuestas abiertas',
  PRIMARY KEY (aplicacion_id, pregunta_id),
  CONSTRAINT fk_rc_aplicacion FOREIGN KEY (aplicacion_id) REFERENCES aplicaciones_cuestionario(id) ON DELETE CASCADE,
  CONSTRAINT fk_rc_pregunta FOREIGN KEY (pregunta_id) REFERENCES preguntas(id),
  CONSTRAINT chk_rc_valor CHECK (valor IS NULL OR valor <= 3)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. ESTADO DE ÁNIMO (RF06)
-- ---------------------------------------------------------------------

CREATE TABLE registros_animo (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id  BIGINT UNSIGNED NOT NULL,
  valor       TINYINT UNSIGNED NOT NULL COMMENT '1 muy mal, 2 mal, 3 normal, 4 bien, 5 muy bien',
  nota        VARBINARY(4096) NULL COMMENT '[cifrado]',
  creado_en   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_ra_usuario_fecha (usuario_id, creado_en),
  CONSTRAINT fk_ra_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE,
  CONSTRAINT chk_ra_valor CHECK (valor BETWEEN 1 AND 5)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 4. CHAT CON RAYITO Y ALERTAS (RF08, RF09, RF10, RF34, RF43)
-- ---------------------------------------------------------------------

CREATE TABLE conversaciones (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id  BIGINT UNSIGNED NOT NULL,
  iniciada_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_conv_usuario (usuario_id, iniciada_en),
  CONSTRAINT fk_conv_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE mensajes_ia (
  id               BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  conversacion_id  BIGINT UNSIGNED NOT NULL,
  emisor           ENUM('usuario','rayito') NOT NULL,
  contenido        BLOB NOT NULL COMMENT '[cifrado] Solo el usuario (y su psicólogo con permiso) puede leerlo',
  nivel_riesgo     ENUM('sin_riesgo','moderado','muy_alto') NULL COMMENT 'Solo en mensajes del usuario',
  tipo_riesgo      ENUM('ninguno','pensamientos_muerte','autolesiones','intencion_suicida','dano_otros') NULL,
  modelo           VARCHAR(50) NULL COMMENT 'Ej. claude-haiku-5-5, claude-sonnet-5-5',
  creado_en        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_mia_conv (conversacion_id, creado_en),
  KEY idx_mia_riesgo (nivel_riesgo),
  CONSTRAINT fk_mia_conv FOREIGN KEY (conversacion_id) REFERENCES conversaciones(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE alertas (
  id                    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id            BIGINT UNSIGNED NOT NULL,
  origen                ENUM('bot','boton','cuestionario','psicologo') NOT NULL,
  nivel                 ENUM('moderado','muy_alto') NOT NULL,
  tipo_riesgo           ENUM('pensamientos_muerte','autolesiones','intencion_suicida','dano_otros','no_especificado') NOT NULL DEFAULT 'no_especificado',
  mensaje_id            BIGINT UNSIGNED NULL COMMENT 'Mensaje que la disparó, si vino del chat',
  aplicacion_id         BIGINT UNSIGNED NULL COMMENT 'Cuestionario que la disparó, si vino del tamizaje',
  consentimiento_usuario BOOLEAN NULL COMMENT 'Riesgo moderado: el usuario aceptó que se avisara. NULL si fue automática',
  ubicacion             VARBINARY(512) NULL COMMENT '[cifrado] Lat/long al momento de la alerta',
  estado                ENUM('creada','enviada','atendida','cerrada','fallida') NOT NULL DEFAULT 'creada',
  creado_en             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  actualizado_en        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  KEY idx_al_usuario (usuario_id, creado_en),
  KEY idx_al_estado (estado),
  CONSTRAINT fk_al_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE,
  CONSTRAINT fk_al_mensaje FOREIGN KEY (mensaje_id) REFERENCES mensajes_ia(id) ON DELETE SET NULL,
  CONSTRAINT fk_al_aplicacion FOREIGN KEY (aplicacion_id) REFERENCES aplicaciones_cuestionario(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- A quién se avisó en cada alerta (una alerta puede ir a varios destinos)
CREATE TABLE alertas_destinos (
  id                 BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  alerta_id          BIGINT UNSIGNED NOT NULL,
  destino            ENUM('linea_crisis','autoridades','psicologo','contacto_confianza') NOT NULL,
  contacto_id        BIGINT UNSIGNED NULL,
  psicologo_id       BIGINT UNSIGNED NULL COMMENT 'Se enlaza a la tabla psicologos en la etapa 2',
  medio              ENUM('llamada','sms','notificacion','correo') NOT NULL,
  estado             ENUM('pendiente','enviado','fallido') NOT NULL DEFAULT 'pendiente',
  enviado_en         DATETIME NULL,
  KEY idx_ad_alerta (alerta_id),
  CONSTRAINT fk_ad_alerta FOREIGN KEY (alerta_id) REFERENCES alertas(id) ON DELETE CASCADE,
  CONSTRAINT fk_ad_contacto FOREIGN KEY (contacto_id) REFERENCES contactos_confianza(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- Límites diarios: 20 mensajes gratis (RF43) y 30 minutos de juego (RF46)
CREATE TABLE uso_diario (
  usuario_id        BIGINT UNSIGNED NOT NULL,
  fecha             DATE NOT NULL,
  mensajes_enviados SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  minutos_juego     SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (usuario_id, fecha),
  CONSTRAINT fk_ud_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. NOTIFICACIONES Y BITÁCORA
-- ---------------------------------------------------------------------

CREATE TABLE notificaciones (
  id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  usuario_id  BIGINT UNSIGNED NOT NULL,
  tipo        ENUM('registrar_animo','recordatorio','sistema') NOT NULL,
  titulo      VARCHAR(150) NOT NULL,
  cuerpo      VARCHAR(500) NOT NULL,
  enviada_en  DATETIME NULL,
  leida_en    DATETIME NULL,
  creado_en   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_not_usuario (usuario_id, creado_en),
  CONSTRAINT fk_not_usuario FOREIGN KEY (usuario_id) REFERENCES usuarios(id) ON DELETE CASCADE
) ENGINE=InnoDB COMMENT='RF20';

-- Quién vio qué dato sensible y cuándo. No se borra con la cuenta
-- del usuario: guarda el id, no datos personales.
CREATE TABLE bitacora_accesos (
  id                BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  quien_usuario_id  BIGINT UNSIGNED NULL COMMENT 'Quién accedió (NULL = proceso del sistema)',
  accion            ENUM('leer','crear','modificar','borrar','exportar') NOT NULL,
  recurso           VARCHAR(50) NOT NULL COMMENT 'Ej. mensajes_ia, registros_animo',
  recurso_id        BIGINT UNSIGNED NULL,
  titular_usuario_id BIGINT UNSIGNED NULL COMMENT 'De quién es el dato',
  motivo            VARCHAR(255) NULL,
  ip                VARBINARY(16) NULL,
  creado_en         DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  KEY idx_ba_titular (titular_usuario_id, creado_en),
  KEY idx_ba_quien (quien_usuario_id, creado_en)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. DATOS INICIALES
-- Solo se registran los cuestionarios. El texto de las preguntas se
-- cargará desde las versiones oficiales en español (pendiente de
-- descargar del sitio del NIMH y de phqscreeners.com), no se escribe
-- de memoria.
-- ---------------------------------------------------------------------

INSERT INTO cuestionarios (codigo, nombre, version, idioma, fuente) VALUES
  ('PHQ9_ASQ', 'PHQ-9 + ASQ (herramienta combinada del NIMH)', 'pendiente', 'es-MX', 'www.nimh.nih.gov/ASQ'),
  ('GAD7',     'GAD-7 (ansiedad)',                              'pendiente', 'es-MX', 'www.phqscreeners.com');
