-- ============================================================================
-- EXACONTROL (SULLU) - Esquema consolidado e idempotente para PostgreSQL 15.10
-- Generado desde Backend/prisma/schema.prisma + migraciones HU21 + seed base
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS "public";

DO $$ BEGIN
  CREATE TYPE "EstadoAula" AS ENUM ('DISPONIBLE', 'RESERVADO', 'MANTENIMIENTO', 'INHABILITADO', 'EN_REMODELACION');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  CREATE TYPE "EstadoReserva" AS ENUM ('RESERVADO', 'CANCELADO', 'FINALIZADO');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  CREATE TYPE "EstadoExamen" AS ENUM ('PROGRAMADO', 'EN_CURSO', 'FINALIZADO', 'CANCELADO');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  CREATE TYPE "EstadoSolicitud" AS ENUM ('PENDIENTE', 'APROBADO', 'RECHAZADO', 'INACTIVO');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  CREATE TYPE "TipoIncidencia" AS ENUM ('NO_HABILITADO', 'NO_ENCONTRADO', 'QR_CADUCADO', 'DOBLE_MARCACION', 'IDENTIDAD_NO_COINCIDE', 'QR_OTRO_EXAMEN', 'QR_NO_VALIDO', 'NO_LLEGO');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  CREATE TYPE "caso_incidencia" AS ENUM ('EXPULSION', 'SUPLANTACION_IDENTIDAD', 'AMONESTACION', 'PROBLEMA_MEDICO', 'RETIRO_VOLUNTARIO', 'INCIDENCIA_TECNICA', 'OTRO');
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
CREATE TABLE IF NOT EXISTS "usuarios" (
    "id" SERIAL NOT NULL,
    "nombre" TEXT NOT NULL,
    "apellido" TEXT,
    "email" TEXT,
    "password_hash" TEXT NOT NULL,
    "telefono" TEXT,
    "session_id" TEXT,
    "deleted_at" TIMESTAMP,
    "debe_cambiar_password" BOOLEAN NOT NULL DEFAULT false,
    "debe_configurar_perfil" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "usuarios_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "modulos" (
    "id" SERIAL NOT NULL,
    "nombre" TEXT NOT NULL,
    "activo" BOOLEAN NOT NULL DEFAULT true,

    CONSTRAINT "modulos_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "permisos" (
    "id" SERIAL NOT NULL,
    "modulo_id" INTEGER NOT NULL,
    "clave" TEXT NOT NULL,
    "descripcion" TEXT,

    CONSTRAINT "permisos_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "roles" (
    "id" SERIAL NOT NULL,
    "nombre" TEXT NOT NULL,
    "descripcion" TEXT,
    "es_plantilla" BOOLEAN NOT NULL DEFAULT false,
    "deleted_at" TIMESTAMP(3),

    CONSTRAINT "roles_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "rol_permiso" (
    "rol_id" INTEGER NOT NULL,
    "permiso_id" INTEGER NOT NULL,

    CONSTRAINT "rol_permiso_pkey" PRIMARY KEY ("rol_id","permiso_id")
);
CREATE TABLE IF NOT EXISTS "usuario_rol" (
    "usuario_id" INTEGER NOT NULL,
    "rol_id" INTEGER NOT NULL,

    CONSTRAINT "usuario_rol_pkey" PRIMARY KEY ("usuario_id","rol_id")
);
CREATE TABLE IF NOT EXISTS "rol_modulo" (
    "rol_id" INTEGER NOT NULL,
    "modulo_id" INTEGER NOT NULL,

    CONSTRAINT "rol_modulo_pkey" PRIMARY KEY ("rol_id","modulo_id")
);
CREATE TABLE IF NOT EXISTS "facultades" (
    "id" SERIAL NOT NULL,
    "nombre" TEXT NOT NULL,

    CONSTRAINT "facultades_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "carreras" (
    "id" SERIAL NOT NULL,
    "id_facultad" INTEGER NOT NULL,
    "nombre" TEXT NOT NULL,

    CONSTRAINT "carreras_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "materias" (
    "id" SERIAL NOT NULL,
    "sigla" TEXT,
    "nombre" TEXT NOT NULL,

    CONSTRAINT "materias_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "carrera_materia" (
    "id_carrera" INTEGER NOT NULL,
    "id_materia" INTEGER NOT NULL,

    CONSTRAINT "carrera_materia_pkey" PRIMARY KEY ("id_carrera","id_materia")
);
CREATE TABLE IF NOT EXISTS "usuario_alcance" (
    "id" SERIAL NOT NULL,
    "id_usuario" INTEGER NOT NULL,
    "id_facultad" INTEGER,
    "id_carrera" INTEGER,
    "id_materia" INTEGER,

    CONSTRAINT "usuario_alcance_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "tipo_aula" (
    "id" SERIAL NOT NULL,
    "nombre" TEXT NOT NULL,

    CONSTRAINT "tipo_aula_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "ambientes" (
    "id" SERIAL NOT NULL,
    "nombre" TEXT NOT NULL,
    "capacidad" INTEGER NOT NULL,
    "id_facultad" INTEGER,
    "id_tipoAula" INTEGER,
    "estadoAula" "EstadoAula" NOT NULL DEFAULT 'DISPONIBLE',

    CONSTRAINT "ambientes_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "horario_fijo" (
    "id" SERIAL NOT NULL,
    "periodo_nombre" TEXT NOT NULL,
    "dia_semana" TEXT,
    "hora_ini" TIME NOT NULL,
    "hora_fin" TIME NOT NULL,

    CONSTRAINT "horario_fijo_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "reserva_ambiente" (
    "id" SERIAL NOT NULL,
    "ambiente_id" INTEGER NOT NULL,
    "docente_id" INTEGER NOT NULL,
    "horario_fijo_id" INTEGER NOT NULL,
    "fecha" DATE NOT NULL,
    "estado" "EstadoReserva" NOT NULL DEFAULT 'RESERVADO',

    CONSTRAINT "reserva_ambiente_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "examenes" (
    "id" SERIAL NOT NULL,
    "id_reservaAmbiente" INTEGER NOT NULL,
    "id_usuario" INTEGER NOT NULL,
    "tipo_examen" TEXT NOT NULL,
    "normas_ex" TEXT,
    "id_EstadoExam" INTEGER NOT NULL,
    "creado_en" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "fue_editado" BOOLEAN NOT NULL DEFAULT false,
    "estado" "EstadoExamen" NOT NULL DEFAULT 'PROGRAMADO',

    CONSTRAINT "examenes_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "examen_carrera_materia" (
    "id_examen" INTEGER NOT NULL,
    "id_carrera" INTEGER NOT NULL,
    "id_materia" INTEGER NOT NULL,

    CONSTRAINT "examen_carrera_materia_pkey" PRIMARY KEY ("id_examen","id_carrera","id_materia")
);
CREATE TABLE IF NOT EXISTS "cargas_estudiantes" (
    "id" SERIAL NOT NULL,
    "archivo_nombre" TEXT NOT NULL,
    "fecha_carga" TIMESTAMP NOT NULL,
    "cargado_por" INTEGER NOT NULL,
    "cantidad_registros" INTEGER NOT NULL,

    CONSTRAINT "cargas_estudiantes_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "estudiantes" (
    "id" SERIAL NOT NULL,
    "cod_sis" TEXT NOT NULL,
    "nombre" TEXT NOT NULL,
    "apellido" TEXT,
    "ci" TEXT,
    "carga_id" INTEGER,
    "usuario_id" INTEGER,
    "perfil_completo" BOOLEAN NOT NULL DEFAULT false,
    "foto_url" TEXT,
    "qr_version" INTEGER NOT NULL DEFAULT 1,
    "telefono" TEXT,

    CONSTRAINT "estudiantes_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "fotos_estudiante" (
    "id" SERIAL NOT NULL,
    "estudiante_id" INTEGER NOT NULL,
    "archivo" TEXT NOT NULL,
    "hash_sha256" TEXT NOT NULL,
    "estado" TEXT NOT NULL DEFAULT 'ACTIVA',
    "similitud" DOUBLE PRECISION,
    "creada_en" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "fotos_estudiante_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "examen_estudiante" (
    "id_estudiante" INTEGER NOT NULL,
    "id_examen" INTEGER NOT NULL,
    "estado_habilitado" BOOLEAN NOT NULL DEFAULT true,
    "motivo_inhabilitacion" TEXT,

    CONSTRAINT "examen_estudiante_pkey" PRIMARY KEY ("id_estudiante","id_examen")
);
CREATE TABLE IF NOT EXISTS "codigos_qr" (
    "id" SERIAL NOT NULL,
    "estudiante_id" INTEGER NOT NULL,
    "token" TEXT NOT NULL,
    "generado_en" TIMESTAMP NOT NULL,
    "expira_en" TIMESTAMP NOT NULL,
    "tipo" VARCHAR(50) NOT NULL DEFAULT 'personal',
    "examen_id" INTEGER,

    CONSTRAINT "codigos_qr_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "ingresos" (
    "id" SERIAL NOT NULL,
    "estudiante_id" INTEGER NOT NULL,
    "examen_id" INTEGER NOT NULL,
    "fecha_hora" TIMESTAMP NOT NULL,
    "metodo" TEXT NOT NULL,
    "registrado_por" INTEGER NOT NULL,
    "cliente_sync_id" TEXT,
    "es_offline" BOOLEAN NOT NULL DEFAULT false,
    "caso_excepcional" VARCHAR(50),

    CONSTRAINT "ingresos_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "docente_colaborador" (
    "id" SERIAL NOT NULL,
    "id_docente" INTEGER NOT NULL,
    "id_colaborador" INTEGER,
    "estado_solicitud" "EstadoSolicitud" NOT NULL DEFAULT 'PENDIENTE',
    "aprobado_por" INTEGER,
    "fecha_solicitud" TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "fecha_respuesta" TIMESTAMP,
    "correo_solicitado" TEXT,
    "nombres_solicitados" TEXT,
    "apellidos_solicitados" TEXT,

    CONSTRAINT "docente_colaborador_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "examen_controlador" (
    "id" SERIAL NOT NULL,
    "deleted_at" TIMESTAMP,
    "id_examen" INTEGER NOT NULL,
    "id_colaborador" INTEGER NOT NULL,
    "asignado_por" INTEGER NOT NULL,
    "fecha_asignacion" TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "rol_asignacion" TEXT NOT NULL DEFAULT 'Control principal',

    CONSTRAINT "examen_controlador_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "incidencia_ingreso" (
    "id" SERIAL NOT NULL,
    "id_examen" INTEGER NOT NULL,
    "registrado_por" INTEGER,
    "id_estudiante" INTEGER,
    "cod_sis_ingresado" TEXT,
    "ci_ingresado" TEXT,
    "nombre_referencial" TEXT,
    "tipo_incidencia" "TipoIncidencia" NOT NULL,
    "descripcion" TEXT,
    "fecha_hora" TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "cliente_sync_id" TEXT,

    CONSTRAINT "incidencia_ingreso_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "token_recuperacion" (
    "id" SERIAL NOT NULL,
    "token" TEXT NOT NULL,
    "id_usuario" INTEGER NOT NULL,
    "usado" BOOLEAN NOT NULL DEFAULT false,
    "expira_en" TIMESTAMP NOT NULL,
    "creado_en" TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "token_recuperacion_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "programacion_respaldos" (
    "id" INTEGER NOT NULL,
    "proximo_automatico" TIMESTAMPTZ(3),
    "latido" TIMESTAMPTZ(3),
    "ejecucion" TEXT,
    "manual_pendiente" BOOLEAN NOT NULL DEFAULT false,
    "resultado_manual" TEXT,

    CONSTRAINT "programacion_respaldos_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "ejecuciones_respaldo" (
    "fecha_hora" TIMESTAMPTZ(3) NOT NULL,
    "archivo" TEXT NOT NULL,
    "estado" TEXT NOT NULL,
    "tamano_bytes" BIGINT,
    "restaurado_en_prueba" BOOLEAN NOT NULL,

    CONSTRAINT "ejecuciones_respaldo_pkey" PRIMARY KEY ("fecha_hora","archivo")
);
CREATE TABLE IF NOT EXISTS "restauraciones_respaldo" (
    "id" SERIAL NOT NULL,
    "fecha_respaldo" TIMESTAMPTZ(3) NOT NULL,
    "archivo" TEXT NOT NULL,
    "estado" TEXT NOT NULL,
    "solicitado_por" INTEGER NOT NULL,
    "solicitada_en" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "base_restaurada" TEXT,
    "error" TEXT,

    CONSTRAINT "restauraciones_respaldo_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "bitacora_auditoria" (
    "id" SERIAL NOT NULL,
    "usuario_id" INTEGER,
    "accion" VARCHAR(50) NOT NULL,
    "modulo" VARCHAR(50) NOT NULL,
    "tabla_afectada" VARCHAR(50),
    "registro_id" INTEGER,
    "registro_clave" JSONB,
    "usuario_nombre" TEXT,
    "detalles_anterior" JSONB,
    "detalles_nuevo" JSONB,
    "ip_origen" VARCHAR(45),
    "fecha_hora" TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "bitacora_auditoria_pkey" PRIMARY KEY ("id")
);
CREATE TABLE IF NOT EXISTS "expulsion" (
    "id" SERIAL NOT NULL,
    "examen_id" INTEGER NOT NULL,
    "estudiante_id" INTEGER NOT NULL,
    "docente_id" INTEGER NOT NULL,
    "caso" "caso_incidencia" NOT NULL DEFAULT 'EXPULSION',
    "motivo" VARCHAR(50) NOT NULL,
    "detalle" VARCHAR(500) NOT NULL DEFAULT '',
    "fecha_hora" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "expulsion_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "usuarios_email_key" ON "usuarios"("email");
CREATE UNIQUE INDEX IF NOT EXISTS "modulos_nombre_key" ON "modulos"("nombre");
CREATE UNIQUE INDEX IF NOT EXISTS "permisos_clave_key" ON "permisos"("clave");
CREATE UNIQUE INDEX IF NOT EXISTS "roles_nombre_key" ON "roles"("nombre");
CREATE UNIQUE INDEX IF NOT EXISTS "facultades_nombre_key" ON "facultades"("nombre");
CREATE UNIQUE INDEX IF NOT EXISTS "estudiantes_cod_sis_key" ON "estudiantes"("cod_sis");
CREATE UNIQUE INDEX IF NOT EXISTS "estudiantes_usuario_id_key" ON "estudiantes"("usuario_id");
CREATE INDEX IF NOT EXISTS "fotos_estudiante_estudiante_id_estado_idx" ON "fotos_estudiante"("estudiante_id", "estado");
CREATE UNIQUE INDEX IF NOT EXISTS "codigos_qr_token_key" ON "codigos_qr"("token");
CREATE INDEX IF NOT EXISTS "codigos_qr_estudiante_id_examen_id_tipo_idx" ON "codigos_qr"("estudiante_id", "examen_id", "tipo");
CREATE UNIQUE INDEX IF NOT EXISTS "ingresos_cliente_sync_id_key" ON "ingresos"("cliente_sync_id");
CREATE INDEX IF NOT EXISTS "ingresos_examen_id_fecha_hora_idx" ON "ingresos"("examen_id", "fecha_hora");
CREATE UNIQUE INDEX IF NOT EXISTS "ingresos_estudiante_id_examen_id_key" ON "ingresos"("estudiante_id", "examen_id");
CREATE UNIQUE INDEX IF NOT EXISTS "examen_controlador_id_examen_id_colaborador_key" ON "examen_controlador"("id_examen", "id_colaborador");
CREATE UNIQUE INDEX IF NOT EXISTS "incidencia_ingreso_cliente_sync_id_key" ON "incidencia_ingreso"("cliente_sync_id");
CREATE INDEX IF NOT EXISTS "incidencia_ingreso_id_examen_tipo_incidencia_fecha_hora_idx" ON "incidencia_ingreso"("id_examen", "tipo_incidencia", "fecha_hora");
CREATE UNIQUE INDEX IF NOT EXISTS "token_recuperacion_token_key" ON "token_recuperacion"("token");
CREATE UNIQUE INDEX IF NOT EXISTS "restauraciones_respaldo_fecha_respaldo_archivo_key" ON "restauraciones_respaldo"("fecha_respaldo", "archivo");
CREATE INDEX IF NOT EXISTS "bitacora_auditoria_fecha_hora_id_idx" ON "bitacora_auditoria"("fecha_hora", "id");
CREATE INDEX IF NOT EXISTS "bitacora_auditoria_usuario_id_fecha_hora_idx" ON "bitacora_auditoria"("usuario_id", "fecha_hora");
CREATE INDEX IF NOT EXISTS "bitacora_auditoria_accion_fecha_hora_idx" ON "bitacora_auditoria"("accion", "fecha_hora");
CREATE INDEX IF NOT EXISTS "bitacora_auditoria_tabla_afectada_fecha_hora_idx" ON "bitacora_auditoria"("tabla_afectada", "fecha_hora");
CREATE INDEX IF NOT EXISTS "expulsion_examen_id_fecha_hora_idx" ON "expulsion"("examen_id", "fecha_hora" DESC);
CREATE UNIQUE INDEX IF NOT EXISTS "expulsion_examen_id_estudiante_id_key" ON "expulsion"("examen_id", "estudiante_id");
DO $$ BEGIN
  ALTER TABLE "permisos" ADD CONSTRAINT "permisos_modulo_id_fkey" FOREIGN KEY ("modulo_id") REFERENCES "modulos"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "rol_permiso" ADD CONSTRAINT "rol_permiso_rol_id_fkey" FOREIGN KEY ("rol_id") REFERENCES "roles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "rol_permiso" ADD CONSTRAINT "rol_permiso_permiso_id_fkey" FOREIGN KEY ("permiso_id") REFERENCES "permisos"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "usuario_rol" ADD CONSTRAINT "usuario_rol_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "usuarios"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "usuario_rol" ADD CONSTRAINT "usuario_rol_rol_id_fkey" FOREIGN KEY ("rol_id") REFERENCES "roles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "rol_modulo" ADD CONSTRAINT "rol_modulo_rol_id_fkey" FOREIGN KEY ("rol_id") REFERENCES "roles"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "rol_modulo" ADD CONSTRAINT "rol_modulo_modulo_id_fkey" FOREIGN KEY ("modulo_id") REFERENCES "modulos"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "carreras" ADD CONSTRAINT "carreras_id_facultad_fkey" FOREIGN KEY ("id_facultad") REFERENCES "facultades"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "carrera_materia" ADD CONSTRAINT "carrera_materia_id_carrera_fkey" FOREIGN KEY ("id_carrera") REFERENCES "carreras"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "carrera_materia" ADD CONSTRAINT "carrera_materia_id_materia_fkey" FOREIGN KEY ("id_materia") REFERENCES "materias"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "usuario_alcance" ADD CONSTRAINT "usuario_alcance_id_usuario_fkey" FOREIGN KEY ("id_usuario") REFERENCES "usuarios"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "usuario_alcance" ADD CONSTRAINT "usuario_alcance_id_facultad_fkey" FOREIGN KEY ("id_facultad") REFERENCES "facultades"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "usuario_alcance" ADD CONSTRAINT "usuario_alcance_id_carrera_fkey" FOREIGN KEY ("id_carrera") REFERENCES "carreras"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "usuario_alcance" ADD CONSTRAINT "usuario_alcance_id_materia_fkey" FOREIGN KEY ("id_materia") REFERENCES "materias"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "ambientes" ADD CONSTRAINT "ambientes_id_facultad_fkey" FOREIGN KEY ("id_facultad") REFERENCES "facultades"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "ambientes" ADD CONSTRAINT "ambientes_id_tipoAula_fkey" FOREIGN KEY ("id_tipoAula") REFERENCES "tipo_aula"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "reserva_ambiente" ADD CONSTRAINT "reserva_ambiente_ambiente_id_fkey" FOREIGN KEY ("ambiente_id") REFERENCES "ambientes"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "reserva_ambiente" ADD CONSTRAINT "reserva_ambiente_docente_id_fkey" FOREIGN KEY ("docente_id") REFERENCES "usuarios"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "reserva_ambiente" ADD CONSTRAINT "reserva_ambiente_horario_fijo_id_fkey" FOREIGN KEY ("horario_fijo_id") REFERENCES "horario_fijo"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examenes" ADD CONSTRAINT "examenes_id_reservaAmbiente_fkey" FOREIGN KEY ("id_reservaAmbiente") REFERENCES "reserva_ambiente"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examenes" ADD CONSTRAINT "examenes_id_usuario_fkey" FOREIGN KEY ("id_usuario") REFERENCES "usuarios"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examen_carrera_materia" ADD CONSTRAINT "examen_carrera_materia_id_examen_fkey" FOREIGN KEY ("id_examen") REFERENCES "examenes"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examen_carrera_materia" ADD CONSTRAINT "examen_carrera_materia_id_carrera_id_materia_fkey" FOREIGN KEY ("id_carrera", "id_materia") REFERENCES "carrera_materia"("id_carrera", "id_materia") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "cargas_estudiantes" ADD CONSTRAINT "cargas_estudiantes_cargado_por_fkey" FOREIGN KEY ("cargado_por") REFERENCES "usuarios"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "estudiantes" ADD CONSTRAINT "estudiantes_carga_id_fkey" FOREIGN KEY ("carga_id") REFERENCES "cargas_estudiantes"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "estudiantes" ADD CONSTRAINT "estudiantes_usuario_id_fkey" FOREIGN KEY ("usuario_id") REFERENCES "usuarios"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "fotos_estudiante" ADD CONSTRAINT "fotos_estudiante_estudiante_id_fkey" FOREIGN KEY ("estudiante_id") REFERENCES "estudiantes"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examen_estudiante" ADD CONSTRAINT "examen_estudiante_id_estudiante_fkey" FOREIGN KEY ("id_estudiante") REFERENCES "estudiantes"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examen_estudiante" ADD CONSTRAINT "examen_estudiante_id_examen_fkey" FOREIGN KEY ("id_examen") REFERENCES "examenes"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "codigos_qr" ADD CONSTRAINT "codigos_qr_estudiante_id_fkey" FOREIGN KEY ("estudiante_id") REFERENCES "estudiantes"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "codigos_qr" ADD CONSTRAINT "codigos_qr_examen_id_fkey" FOREIGN KEY ("examen_id") REFERENCES "examenes"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "ingresos" ADD CONSTRAINT "ingresos_estudiante_id_fkey" FOREIGN KEY ("estudiante_id") REFERENCES "estudiantes"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "ingresos" ADD CONSTRAINT "ingresos_examen_id_fkey" FOREIGN KEY ("examen_id") REFERENCES "examenes"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "ingresos" ADD CONSTRAINT "ingresos_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "usuarios"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "docente_colaborador" ADD CONSTRAINT "docente_colaborador_id_docente_fkey" FOREIGN KEY ("id_docente") REFERENCES "usuarios"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "docente_colaborador" ADD CONSTRAINT "docente_colaborador_id_colaborador_fkey" FOREIGN KEY ("id_colaborador") REFERENCES "usuarios"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "docente_colaborador" ADD CONSTRAINT "docente_colaborador_aprobado_por_fkey" FOREIGN KEY ("aprobado_por") REFERENCES "usuarios"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examen_controlador" ADD CONSTRAINT "examen_controlador_id_examen_fkey" FOREIGN KEY ("id_examen") REFERENCES "examenes"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examen_controlador" ADD CONSTRAINT "examen_controlador_id_colaborador_fkey" FOREIGN KEY ("id_colaborador") REFERENCES "usuarios"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "examen_controlador" ADD CONSTRAINT "examen_controlador_asignado_por_fkey" FOREIGN KEY ("asignado_por") REFERENCES "usuarios"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "incidencia_ingreso" ADD CONSTRAINT "incidencia_ingreso_id_examen_fkey" FOREIGN KEY ("id_examen") REFERENCES "examenes"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "incidencia_ingreso" ADD CONSTRAINT "incidencia_ingreso_registrado_por_fkey" FOREIGN KEY ("registrado_por") REFERENCES "usuarios"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "incidencia_ingreso" ADD CONSTRAINT "incidencia_ingreso_id_estudiante_fkey" FOREIGN KEY ("id_estudiante") REFERENCES "estudiantes"("id") ON DELETE SET NULL ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "token_recuperacion" ADD CONSTRAINT "token_recuperacion_id_usuario_fkey" FOREIGN KEY ("id_usuario") REFERENCES "usuarios"("id") ON DELETE CASCADE ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "restauraciones_respaldo" ADD CONSTRAINT "restauraciones_respaldo_fecha_respaldo_archivo_fkey" FOREIGN KEY ("fecha_respaldo", "archivo") REFERENCES "ejecuciones_respaldo"("fecha_hora", "archivo") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "expulsion" ADD CONSTRAINT "expulsion_examen_id_fkey" FOREIGN KEY ("examen_id") REFERENCES "examenes"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "expulsion" ADD CONSTRAINT "expulsion_estudiante_id_fkey" FOREIGN KEY ("estudiante_id") REFERENCES "estudiantes"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
DO $$ BEGIN
  ALTER TABLE "expulsion" ADD CONSTRAINT "expulsion_docente_id_fkey" FOREIGN KEY ("docente_id") REFERENCES "usuarios"("id") ON DELETE RESTRICT ON UPDATE CASCADE;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- Índice único parcial HU21 (una reserva puede tener exámenes cancelados, máximo un examen activo)
DROP INDEX IF EXISTS "examenes_id_reservaAmbiente_key";
CREATE UNIQUE INDEX IF NOT EXISTS "examenes_reserva_activa_key" ON "examenes" ("id_reservaAmbiente") WHERE estado <> 'CANCELADO';

-- Tabla de archivo de registros eliminados HU21
CREATE TABLE IF NOT EXISTS "archivo_registros_hu21" (
  "id" BIGSERIAL PRIMARY KEY,
  "tabla_origen" TEXT NOT NULL,
  "registro_clave" JSONB NOT NULL,
  "datos" JSONB NOT NULL,
  "usuario_id" INTEGER,
  "usuario_nombre" TEXT NOT NULL,
  "fecha_hora" TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
  "ip_origen" VARCHAR(45)
);
CREATE INDEX IF NOT EXISTS "archivo_registros_hu21_tabla_fecha_idx" ON "archivo_registros_hu21" ("tabla_origen", "fecha_hora");
CREATE INDEX IF NOT EXISTS "archivo_registros_hu21_clave_idx" ON "archivo_registros_hu21" USING GIN ("registro_clave");

-- Tabla interna de Prisma para compatibilidad con prisma migrate status/deploy
CREATE TABLE IF NOT EXISTS "_prisma_migrations" (
  "id" VARCHAR(36) PRIMARY KEY,
  "checksum" VARCHAR(64) NOT NULL,
  "finished_at" TIMESTAMPTZ,
  "migration_name" VARCHAR(255) NOT NULL,
  "logs" TEXT,
  "rolled_back_at" TIMESTAMPTZ,
  "started_at" TIMESTAMPTZ NOT NULL DEFAULT now(),
  "applied_steps_count" INTEGER NOT NULL DEFAULT 0
);

-- Compatibilidad HU21: bitacora_auditoria sin FK rígida a usuarios
ALTER TABLE "bitacora_auditoria" DROP CONSTRAINT IF EXISTS "bitacora_auditoria_usuario_id_fkey";

INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '91ddc374-b87d-48d0-a658-5d9a4e511f63', 'a25f6e3aae4b4d07376630f036330cc792c270ee7ffd1eb937f0c3a779263592', now(), '20260913002115_init', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20260913002115_init');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT 'f4b4a4be-2026-421c-af14-c0fdef8611f6', '3689e0db2134f3e57265e503b769fc577b5628fe551047e4ad3448a6091eb95b', now(), '20260918185921_actualizacion_notion', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20260918185921_actualizacion_notion');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT 'eb5241d1-128f-441a-8344-9864bb822f90', '9e5a99c4499edbc347b9ee5bec161f4dadf72c51c7377702b44954443925ea2d', now(), '20260919024435_sync_roles_soft_delete', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20260919024435_sync_roles_soft_delete');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '0dbf444f-c963-40a4-ac12-0a31a0a227ec', '219997f570cc2e5f0b9b41ea26c7f7cdabf513a1012c881b41f895f51b6d0e99', now(), '20260919183051_migrar_a_enums', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20260919183051_migrar_a_enums');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT 'caaf9b01-042a-42d6-8b28-c60d768c6029', '7afe71ecaa02c48223f9ab0fb5463c971a6b0abab4a162a35fbe903c4f653980', now(), '20260920151046_agregar', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20260920151046_agregar');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '19140b5f-6117-48f3-ada1-49acffb8a194', '83e78cde1f7a5147994ea50312bedcdae34abc1f8f5e94974c17805aa88e597d', now(), '20260920174956_single_session', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20260920174956_single_session');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '82fd2d81-5311-4879-8443-4b44704dc14a', '77df283c9e360e6ef656af0092ff80fbd0f7767380b5689d2683fab8643a5403', now(), '20261002040724', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261002040724');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT 'c3fcad30-f610-4deb-bfaa-8f521c3a049f', 'b089273ff9e812aed170ebefda32c19edf2d0ad255614fef7cf58dcd151f11cd', now(), '20261010213032_sprint2_schema', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261010213032_sprint2_schema');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '123b814c-7db2-4a0a-b6f0-3aff20db071f', 'c9e08264ff2a8bd97ce28152bc2444d911e731d7eb366ab52e1d65ee56d9d3a8', now(), '20261017213500_colaborador_campos_solicitud', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261017213500_colaborador_campos_solicitud');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '0f1f2997-9f4a-49e5-879a-195f847cf3f7', '9c92533ed89a71da9a8c911adf5340bfcd2bf66555bad3a1fc4a3a2c749676b3', now(), '20261020001257_agregar_columna_existe', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261020001257_agregar_columna_existe');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '9fc69db0-3f8b-46c2-8d8f-0782af11318e', '24ffef48954516969c037f1a95843374f637a31794e24e39b38616402af6c268', now(), '20261021120000_hu6_usuario_estudiante_perfil', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261021120000_hu6_usuario_estudiante_perfil');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '921abeca-7801-4905-980e-fc5e4a9f100c', '6599f99cdf98b964a8392f0db14fe3b63c7713e29ca7d168a09dd74bd455e726', now(), '20261022030000_hu6_qr_examen_campos', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261022030000_hu6_qr_examen_campos');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT 'f6454995-db7d-4fa6-a866-0d9531ab62f8', '489f6f8d87995dcab9bfa62160ecc36ae438e767e0f81b1c211b9047c87f38f7', now(), '20261023150000_incidencia_cliente_sync_id', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261023150000_incidencia_cliente_sync_id');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '2c2b941a-ed95-4006-b267-1e5ff4fb47d3', '47b52f772804fe20e87357a26cd0d467b9031e93911bb81d355320448b226bfe', now(), '20261102155730_add_expulsion', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261102155730_add_expulsion');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT 'a9209e4f-8b10-4913-9965-c35e6c41bee6', '3b29a94f47eff8f6c82e26e5c1af269338ffa1759f3cd00415350ad16cc7a77e', now(), '20261103000000_sprint3_hu17_hu18_hu20', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261103000000_sprint3_hu17_hu18_hu20');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT 'e76d222b-f808-4721-9e4b-4f979d4626b5', '03536452ca0b4ae0a7aa0bd1fecef95a160fcd02162340796b352b1d85c67594', now(), '20261103210000_hu21_auditoria', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261103210000_hu21_auditoria');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '86dda9de-ff94-4581-97b8-aa06fb479f3e', 'ec63ad16759e2d6bdee1c05857ed9c52be7c9b20927e1f99dcb6a252fae2907d', now(), '20261110120500_alinear_expulsiones', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261110120500_alinear_expulsiones');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '5da74a00-d183-40d1-8479-20f3789f0d04', 'e2b91632372b85b91c831f297119ef2131fc731d003b9a9579ff2b5047e4e040', now(), '20261112130500_hu21_compatibilidad', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261112130500_hu21_compatibilidad');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '9cc6f5d7-83f4-4acd-b090-e112a798d2a6', 'ef11cfc33e686a899f24688edee7f1477a48e4f4e26a0bed3e2f83f06fa2a6b3', now(), '20261115180000_hu13_autoaprobacion', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261115180000_hu13_autoaprobacion');
INSERT INTO "_prisma_migrations" ("id", "checksum", "finished_at", "migration_name", "applied_steps_count")
SELECT '898a0fe8-d163-4890-b83f-feeb4d6d602f', '81296534671b6162be63caed0cb9cb0052249e83714e2bbbaec6bb00e4be9ad8', now(), '20261117140000_hu21_respaldos', 1
WHERE NOT EXISTS (SELECT 1 FROM "_prisma_migrations" WHERE "migration_name" = '20261117140000_hu21_respaldos');

-- ============================================================================
-- FUNCIONES Y TRIGGERS DE AUDITORÍA HU21 (idempotentes)
-- ============================================================================

CREATE OR REPLACE FUNCTION public.auditoria_datos_seguros(datos JSONB) RETURNS JSONB LANGUAGE plpgsql IMMUTABLE AS $fn$
DECLARE resultado JSONB; clave TEXT; valor JSONB;
BEGIN
  IF datos IS NULL THEN RETURN NULL; END IF;
  IF jsonb_typeof(datos) = 'object' THEN
    resultado := '{}';
    FOR clave, valor IN SELECT * FROM jsonb_each(datos) LOOP
      IF clave !~* '(password|token|secret|session|contras|hash|foto|archivo|biometr)' THEN
        resultado := resultado || jsonb_build_object(clave, auditoria_datos_seguros(valor));
      END IF;
    END LOOP;
    RETURN resultado;
  ELSIF jsonb_typeof(datos) = 'array' THEN
    SELECT coalesce(jsonb_agg(auditoria_datos_seguros(value)), '[]') INTO resultado FROM jsonb_array_elements(datos);
    RETURN resultado;
  END IF;
  RETURN datos;
END $fn$;

CREATE OR REPLACE FUNCTION public.auditoria_preparar_evento() RETURNS TRIGGER LANGUAGE plpgsql AS $fn$
BEGIN
  NEW.detalles_anterior := auditoria_datos_seguros(NEW.detalles_anterior);
  NEW.detalles_nuevo := auditoria_datos_seguros(NEW.detalles_nuevo);
  NEW.usuario_id := coalesce(NEW.usuario_id, nullif(current_setting('app.usuario_id', true), '')::integer);
  NEW.ip_origen := coalesce(NEW.ip_origen, nullif(current_setting('app.ip', true), ''));
  IF NEW.usuario_nombre IS NULL THEN
    SELECT trim(concat_ws(' ', nombre, apellido)) INTO NEW.usuario_nombre FROM usuarios WHERE id = NEW.usuario_id;
  END IF;
  NEW.usuario_nombre := coalesce(NEW.usuario_nombre, 'Sistema');
  RETURN NEW;
END $fn$;

DROP TRIGGER IF EXISTS auditoria_preparar ON bitacora_auditoria;
CREATE TRIGGER auditoria_preparar BEFORE INSERT ON bitacora_auditoria FOR EACH ROW EXECUTE FUNCTION auditoria_preparar_evento();

CREATE OR REPLACE FUNCTION public.auditoria_inmutable() RETURNS TRIGGER LANGUAGE plpgsql AS $fn$
BEGIN
  RAISE EXCEPTION 'El historial de auditoría es inmutable';
END $fn$;

DROP TRIGGER IF EXISTS auditoria_proteger ON bitacora_auditoria;
CREATE TRIGGER auditoria_proteger BEFORE UPDATE OR DELETE ON bitacora_auditoria FOR EACH ROW EXECUTE FUNCTION auditoria_inmutable();
DROP TRIGGER IF EXISTS auditoria_proteger_truncate ON bitacora_auditoria;
CREATE TRIGGER auditoria_proteger_truncate BEFORE TRUNCATE ON bitacora_auditoria FOR EACH STATEMENT EXECUTE FUNCTION auditoria_inmutable();

CREATE OR REPLACE FUNCTION public.auditoria_identificar_registro(tabla TEXT, datos JSONB)
RETURNS TEXT LANGUAGE plpgsql STABLE AS $fn$
DECLARE nombre TEXT; detalle TEXT; referencia INTEGER;
BEGIN
  IF datos IS NULL THEN RETURN NULL; END IF;
  IF tabla = 'examenes' THEN
    SELECT string_agg(DISTINCT m.nombre, ', ' ORDER BY m.nombre) INTO nombre
      FROM examen_carrera_materia em JOIN materias m ON m.id = em.id_materia
      WHERE em.id_examen = (datos->>'id')::integer;
    SELECT concat_ws(' · ', coalesce(datos->>'tipo_examen', e.tipo_examen), a.nombre)
      INTO detalle FROM examenes e JOIN reserva_ambiente r ON r.id = e."id_reservaAmbiente"
      JOIN ambientes a ON a.id = r.ambiente_id WHERE e.id = (datos->>'id')::integer;
    RETURN concat_ws(' · ', 'Examen: ' || coalesce(nombre, 'sin materia vinculada'),
      coalesce(nullif(detalle, ''), datos->>'tipo_examen'));
  ELSIF tabla IN ('usuarios', 'estudiantes') THEN
    RETURN concat_ws(' · ', nullif(trim(concat_ws(' ', datos->>'nombre', datos->>'apellido')), ''),
      coalesce(datos->>'correo', datos->>'email', datos->>'cod_sis'));
  ELSIF tabla IN ('docente_colaborador', 'examen_controlador') THEN
    SELECT trim(concat_ws(' ', u.nombre, u.apellido)) INTO nombre FROM usuarios u
      WHERE u.id = (datos->>'id_colaborador')::integer;
    RETURN concat_ws(' · ', 'Colaborador: ' || coalesce(nullif(nombre, ''),
      nullif(trim(concat_ws(' ', datos->>'nombres_solicitados', datos->>'apellidos_solicitados')), ''),
      datos->>'correo_solicitado', 'sin nombre disponible'),
      CASE WHEN tabla = 'examen_controlador' THEN 'Examen #' || (datos->>'id_examen') END);
  ELSIF tabla IN ('ambientes', 'materias', 'carreras', 'facultades', 'roles', 'tipo_aula') THEN
    RETURN concat_ws(' · ', datos->>'nombre', datos->>'sigla');
  ELSIF tabla IN ('examen_carrera_materia', 'carrera_materia') THEN
    SELECT m.nombre INTO nombre FROM materias m WHERE m.id = (datos->>'id_materia')::integer;
    SELECT c.nombre INTO detalle FROM carreras c WHERE c.id = (datos->>'id_carrera')::integer;
    RETURN concat_ws(' · ', nombre, detalle, 'Examen #' || (datos->>'id_examen'));
  ELSIF tabla = 'reserva_ambiente' THEN
    SELECT a.nombre INTO nombre FROM ambientes a WHERE a.id = (datos->>'ambiente_id')::integer;
    RETURN concat_ws(' · ', 'Reserva: ' || nombre, datos->>'fecha');
  ELSE
    referencia := coalesce(datos->>'estudiante_id', datos->>'id_estudiante')::integer;
    IF referencia IS NOT NULL THEN
      SELECT trim(concat_ws(' ', e.nombre, e.apellido)) INTO nombre FROM estudiantes e WHERE e.id = referencia;
    ELSE
      referencia := coalesce(datos->>'usuario_id', datos->>'id_usuario')::integer;
      SELECT trim(concat_ws(' ', u.nombre, u.apellido)) INTO nombre FROM usuarios u WHERE u.id = referencia;
    END IF;
    RETURN nullif(concat_ws(' · ', nombre, datos->>'nombre', datos->>'periodo_nombre',
      datos->>'tipo_incidencia', datos->>'metodo',
      'Examen #' || coalesce(datos->>'examen_id', datos->>'id_examen'),
      'Rol #' || (datos->>'rol_id'), 'Permiso #' || (datos->>'permiso_id'),
      'Módulo #' || (datos->>'modulo_id')), '');
  END IF;
END $fn$;

CREATE OR REPLACE FUNCTION public.auditoria_nombre_referencia(tabla TEXT, identificador INTEGER)
RETURNS TEXT LANGUAGE plpgsql STABLE AS $fn$
DECLARE registro JSONB; etiqueta TEXT;
BEGIN
  IF tabla NOT IN ('usuarios','roles','permisos','modulos','facultades','carreras','materias','tipo_aula','ambientes','horario_fijo','examenes','estudiantes','reserva_ambiente') THEN RETURN NULL; END IF;
  EXECUTE format('SELECT to_jsonb(t) FROM %I t WHERE id=$1',tabla) INTO registro USING identificador;
  IF registro IS NULL THEN
    SELECT a.datos INTO registro FROM archivo_registros_hu21 a
      WHERE a.tabla_origen=tabla AND a.registro_clave @> jsonb_build_object('id',identificador)
      ORDER BY a.fecha_hora DESC, a.id DESC LIMIT 1;
  END IF;
  IF registro IS NULL THEN RETURN NULL; END IF;
  IF tabla='permisos' THEN
    etiqueta := coalesce(nullif(registro->>'descripcion',''),registro->>'clave');
  ELSIF tabla IN ('usuarios','estudiantes') THEN
    etiqueta := trim(concat_ws(' ',registro->>'nombre',registro->>'apellido'));
  ELSIF tabla='horario_fijo' THEN
    etiqueta := concat_ws(' · ',registro->>'periodo_nombre',registro->>'dia_semana');
  ELSIF tabla IN ('examenes','reserva_ambiente') THEN
    etiqueta := auditoria_identificar_registro(tabla,registro);
  ELSE etiqueta := concat_ws(' · ',registro->>'nombre',registro->>'sigla');
  END IF;
  RETURN nullif(etiqueta,'');
END $fn$;

CREATE OR REPLACE FUNCTION public.auditoria_referencias(datos JSONB)
RETURNS JSONB LANGUAGE plpgsql STABLE AS $fn$
DECLARE campo TEXT; valor JSONB; tabla TEXT; nombre TEXT; referencias JSONB := '{}';
BEGIN
  IF datos IS NULL OR jsonb_typeof(datos)<>'object' THEN RETURN referencias; END IF;
  FOR campo,valor IN SELECT * FROM jsonb_each(datos) LOOP
    tabla := CASE
      WHEN campo='rol_id' THEN 'roles'
      WHEN campo='permiso_id' THEN 'permisos'
      WHEN campo='modulo_id' THEN 'modulos'
      WHEN campo='id_facultad' THEN 'facultades'
      WHEN campo='id_carrera' THEN 'carreras'
      WHEN campo='id_materia' THEN 'materias'
      WHEN campo='id_tipoAula' THEN 'tipo_aula'
      WHEN campo='ambiente_id' THEN 'ambientes'
      WHEN campo='horario_fijo_id' THEN 'horario_fijo'
      WHEN campo='id_reservaAmbiente' THEN 'reserva_ambiente'
      WHEN campo IN ('usuario_id','id_usuario','docente_id','id_docente','id_colaborador','asignado_por','registrado_por','cargado_por','aprobado_por') THEN 'usuarios'
      WHEN campo IN ('estudiante_id','id_estudiante') THEN 'estudiantes'
      WHEN campo IN ('examen_id','id_examen') THEN 'examenes'
    END;
    IF tabla IS NOT NULL AND valor #>> '{}' ~ '^[0-9]+$' THEN
      nombre := auditoria_nombre_referencia(tabla,(valor #>> '{}')::integer);
      IF nombre IS NOT NULL THEN referencias := referencias || jsonb_build_object(campo,nombre); END IF;
    END IF;
  END LOOP;
  RETURN referencias;
END $fn$;

-- Actualizar auditoria_identificar_registro con soporte de relaciones
CREATE OR REPLACE FUNCTION public.auditoria_identificar_registro(tabla TEXT, datos JSONB)
RETURNS TEXT LANGUAGE plpgsql STABLE AS $fn$
DECLARE nombre TEXT; detalle TEXT; referencia INTEGER;
BEGIN
  IF datos IS NULL THEN RETURN NULL; END IF;
  IF tabla IN ('usuario_rol','rol_permiso','rol_modulo','usuario_alcance') THEN
    SELECT string_agg(value,' · ' ORDER BY key) INTO nombre FROM jsonb_each_text(auditoria_referencias(datos));
    RETURN nombre;
  END IF;
  IF tabla = 'examenes' THEN
    SELECT string_agg(DISTINCT m.nombre, ', ' ORDER BY m.nombre) INTO nombre
      FROM examen_carrera_materia em JOIN materias m ON m.id = em.id_materia
      WHERE em.id_examen = (datos->>'id')::integer;
    SELECT concat_ws(' · ', coalesce(datos->>'tipo_examen', e.tipo_examen), a.nombre)
      INTO detalle FROM examenes e JOIN reserva_ambiente r ON r.id = e."id_reservaAmbiente"
      JOIN ambientes a ON a.id = r.ambiente_id WHERE e.id = (datos->>'id')::integer;
    RETURN concat_ws(' · ', 'Examen: ' || coalesce(nombre, 'sin materia vinculada'),
      coalesce(nullif(detalle, ''), datos->>'tipo_examen'));
  ELSIF tabla IN ('usuarios', 'estudiantes') THEN
    RETURN concat_ws(' · ', nullif(trim(concat_ws(' ', datos->>'nombre', datos->>'apellido')), ''),
      coalesce(datos->>'correo', datos->>'email', datos->>'cod_sis'));
  ELSIF tabla IN ('docente_colaborador', 'examen_controlador') THEN
    SELECT trim(concat_ws(' ', u.nombre, u.apellido)) INTO nombre FROM usuarios u
      WHERE u.id = (datos->>'id_colaborador')::integer;
    RETURN concat_ws(' · ', 'Colaborador: ' || coalesce(nullif(nombre, ''),
      nullif(trim(concat_ws(' ', datos->>'nombres_solicitados', datos->>'apellidos_solicitados')), ''),
      datos->>'correo_solicitado', 'sin nombre disponible'),
      CASE WHEN tabla = 'examen_controlador' THEN 'Examen #' || (datos->>'id_examen') END);
  ELSIF tabla IN ('ambientes', 'materias', 'carreras', 'facultades', 'roles', 'tipo_aula') THEN
    RETURN concat_ws(' · ', datos->>'nombre', datos->>'sigla');
  ELSIF tabla IN ('examen_carrera_materia', 'carrera_materia') THEN
    SELECT m.nombre INTO nombre FROM materias m WHERE m.id = (datos->>'id_materia')::integer;
    SELECT c.nombre INTO detalle FROM carreras c WHERE c.id = (datos->>'id_carrera')::integer;
    RETURN concat_ws(' · ', nombre, detalle, 'Examen #' || (datos->>'id_examen'));
  ELSIF tabla = 'reserva_ambiente' THEN
    SELECT a.nombre INTO nombre FROM ambientes a WHERE a.id = (datos->>'ambiente_id')::integer;
    RETURN concat_ws(' · ', 'Reserva: ' || nombre, datos->>'fecha');
  ELSE
    referencia := coalesce(datos->>'estudiante_id', datos->>'id_estudiante')::integer;
    IF referencia IS NOT NULL THEN
      SELECT trim(concat_ws(' ', e.nombre, e.apellido)) INTO nombre FROM estudiantes e WHERE e.id = referencia;
    ELSE
      referencia := coalesce(datos->>'usuario_id', datos->>'id_usuario')::integer;
      SELECT trim(concat_ws(' ', u.nombre, u.apellido)) INTO nombre FROM usuarios u WHERE u.id = referencia;
    END IF;
    RETURN nullif(concat_ws(' · ', nombre, datos->>'nombre', datos->>'periodo_nombre',
      datos->>'tipo_incidencia', datos->>'metodo',
      'Examen #' || coalesce(datos->>'examen_id', datos->>'id_examen'),
      'Rol #' || (datos->>'rol_id'), 'Permiso #' || (datos->>'permiso_id'),
      'Módulo #' || (datos->>'modulo_id')), '');
  END IF;
END $fn$;

CREATE OR REPLACE FUNCTION public.auditoria_registrar_cambio()
RETURNS trigger LANGUAGE plpgsql AS $function$
DECLARE anterior JSONB; nuevo JSONB; clave JSONB := '{}'; columna TEXT; operacion TEXT; datos JSONB;
BEGIN
  IF TG_OP <> 'INSERT' THEN anterior := auditoria_datos_seguros(to_jsonb(OLD)); END IF;
  IF TG_OP <> 'DELETE' THEN nuevo := auditoria_datos_seguros(to_jsonb(NEW)); END IF;
  IF TG_OP = 'UPDATE' THEN
    IF to_jsonb(OLD) - 'session_id' = to_jsonb(NEW) - 'session_id' THEN RETURN NEW; END IF;
    IF anterior = nuevo THEN
      nuevo := nuevo || jsonb_build_object('_datos_protegidos', 'Actualizados; valores excluidos del historial');
    END IF;
  END IF;
  IF nuevo IS NOT NULL THEN
    nuevo := nuevo || jsonb_build_object('_referencias', auditoria_referencias(nuevo));
  END IF;
  IF anterior IS NOT NULL THEN
    anterior := anterior || jsonb_build_object('_referencias', auditoria_referencias(anterior));
  END IF;
  datos := coalesce(nuevo, anterior);
  IF nuevo IS NOT NULL THEN
    nuevo := nuevo || jsonb_build_object('_registro', auditoria_identificar_registro(TG_TABLE_NAME, nuevo));
  END IF;
  IF anterior IS NOT NULL THEN
    anterior := anterior || jsonb_build_object('_registro', auditoria_identificar_registro(TG_TABLE_NAME, anterior));
  END IF;
  FOR columna IN
    SELECT a.attname FROM pg_index i JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey)
    WHERE i.indrelid = TG_RELID AND i.indisprimary ORDER BY a.attnum
  LOOP
    clave := clave || jsonb_build_object(columna, datos -> columna);
  END LOOP;
  operacion := CASE TG_OP WHEN 'INSERT' THEN 'CREACION' WHEN 'DELETE' THEN 'ELIMINACION' ELSE 'MODIFICACION' END;
  IF TG_OP = 'UPDATE' AND (
    (anterior ->> 'deleted_at' IS NULL AND nuevo ->> 'deleted_at' IS NOT NULL) OR
    (TG_TABLE_NAME = 'examenes' AND anterior ->> 'estado' <> 'CANCELADO' AND nuevo ->> 'estado' = 'CANCELADO') OR
    (TG_TABLE_NAME = 'docente_colaborador' AND anterior ->> 'estado_solicitud' <> 'INACTIVO' AND nuevo ->> 'estado_solicitud' = 'INACTIVO') OR
    (TG_TABLE_NAME = 'reserva_ambiente' AND anterior ->> 'estado' <> 'CANCELADO' AND nuevo ->> 'estado' = 'CANCELADO')
  ) THEN operacion := 'ELIMINACION'; END IF;
  IF TG_OP = 'UPDATE' AND anterior ->> 'deleted_at' IS NOT NULL AND nuevo ->> 'deleted_at' IS NULL THEN operacion := 'CREACION'; END IF;
  INSERT INTO bitacora_auditoria(accion, modulo, tabla_afectada, registro_id, registro_clave, detalles_anterior, detalles_nuevo)
  VALUES(operacion, 'CRUD', TG_TABLE_NAME, (datos ->> 'id')::integer, clave, anterior, nuevo);
  RETURN coalesce(NEW, OLD);
END $function$;

CREATE OR REPLACE FUNCTION public.hu21_archivar_registro() RETURNS TRIGGER LANGUAGE plpgsql AS $fn$
DECLARE datos JSONB := to_jsonb(OLD); clave JSONB := '{}'; columna TEXT;
        actor INTEGER := nullif(current_setting('app.usuario_id', true), '')::integer;
        responsable TEXT;
BEGIN
  FOR columna IN
    SELECT a.attname FROM pg_index i JOIN pg_attribute a ON a.attrelid=i.indrelid AND a.attnum=ANY(i.indkey)
    WHERE i.indrelid=TG_RELID AND i.indisprimary ORDER BY a.attnum
  LOOP
    clave := clave || jsonb_build_object(columna, datos->columna);
  END LOOP;
  SELECT trim(concat_ws(' ', nombre, apellido)) INTO responsable FROM usuarios WHERE id=actor;
  INSERT INTO archivo_registros_hu21(tabla_origen, registro_clave, datos, usuario_id, usuario_nombre, ip_origen)
    VALUES(TG_TABLE_NAME, clave, datos, actor, coalesce(responsable,'Sistema'),
      nullif(current_setting('app.ip',true),''));
  RETURN OLD;
END $fn$;

DO $$ DECLARE tabla TEXT; BEGIN
  FOREACH tabla IN ARRAY ARRAY[
    'usuarios','roles','usuario_rol','rol_permiso','rol_modulo','usuario_alcance',
    'facultades','carreras','materias','carrera_materia','ambientes','tipo_aula','horario_fijo',
    'reserva_ambiente','examen_carrera_materia','cargas_estudiantes','estudiantes',
    'examen_estudiante','ingresos','docente_colaborador','examen_controlador','incidencia_ingreso','fotos_estudiante','codigos_qr','modulos','permisos'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS hu21_auditar ON %I', tabla);
    EXECUTE format('CREATE TRIGGER hu21_auditar AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION auditoria_registrar_cambio()', tabla);
  END LOOP;
  EXECUTE 'DROP TRIGGER IF EXISTS hu21_auditar ON examenes';
  EXECUTE 'CREATE CONSTRAINT TRIGGER hu21_auditar AFTER INSERT OR UPDATE OR DELETE ON examenes DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION auditoria_registrar_cambio()';

  FOREACH tabla IN ARRAY ARRAY[
    'facultades','carreras','materias','carrera_materia',
    'ambientes','tipo_aula','horario_fijo',
    'modulos','permisos','usuario_alcance','usuario_rol','rol_permiso','rol_modulo',
    'examenes','examen_controlador','examen_carrera_materia','examen_estudiante','ingresos','expulsion'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS hu21_conservar ON %I', tabla);
    EXECUTE format('CREATE TRIGGER hu21_conservar BEFORE DELETE ON %I FOR EACH ROW EXECUTE FUNCTION hu21_archivar_registro()', tabla);
  END LOOP;
END $$;

DROP TRIGGER IF EXISTS hu21_archivo_inmutable ON archivo_registros_hu21;
CREATE TRIGGER hu21_archivo_inmutable BEFORE UPDATE OR DELETE ON archivo_registros_hu21 FOR EACH ROW EXECUTE FUNCTION auditoria_inmutable();
DROP TRIGGER IF EXISTS hu21_archivo_no_truncate ON archivo_registros_hu21;
CREATE TRIGGER hu21_archivo_no_truncate BEFORE TRUNCATE ON archivo_registros_hu21 FOR EACH STATEMENT EXECUTE FUNCTION auditoria_inmutable();


-- ============================================================================
-- DATOS INICIALES IDEMPOTENTES (Módulos, Permisos, Roles, Admin, UMSS Base)
-- ============================================================================

SELECT setval(pg_get_serial_sequence('"usuarios"', 'id'), COALESCE((SELECT MAX("id") FROM "usuarios"), 1), (SELECT COUNT(*) > 0 FROM "usuarios"));
SELECT setval(pg_get_serial_sequence('"modulos"', 'id'), COALESCE((SELECT MAX("id") FROM "modulos"), 1), (SELECT COUNT(*) > 0 FROM "modulos"));
SELECT setval(pg_get_serial_sequence('"permisos"', 'id'), COALESCE((SELECT MAX("id") FROM "permisos"), 1), (SELECT COUNT(*) > 0 FROM "permisos"));
SELECT setval(pg_get_serial_sequence('"roles"', 'id'), COALESCE((SELECT MAX("id") FROM "roles"), 1), (SELECT COUNT(*) > 0 FROM "roles"));
SELECT setval(pg_get_serial_sequence('"facultades"', 'id'), COALESCE((SELECT MAX("id") FROM "facultades"), 1), (SELECT COUNT(*) > 0 FROM "facultades"));
SELECT setval(pg_get_serial_sequence('"carreras"', 'id'), COALESCE((SELECT MAX("id") FROM "carreras"), 1), (SELECT COUNT(*) > 0 FROM "carreras"));
SELECT setval(pg_get_serial_sequence('"materias"', 'id'), COALESCE((SELECT MAX("id") FROM "materias"), 1), (SELECT COUNT(*) > 0 FROM "materias"));
SELECT setval(pg_get_serial_sequence('"usuario_alcance"', 'id'), COALESCE((SELECT MAX("id") FROM "usuario_alcance"), 1), (SELECT COUNT(*) > 0 FROM "usuario_alcance"));
SELECT setval(pg_get_serial_sequence('"tipo_aula"', 'id'), COALESCE((SELECT MAX("id") FROM "tipo_aula"), 1), (SELECT COUNT(*) > 0 FROM "tipo_aula"));
SELECT setval(pg_get_serial_sequence('"ambientes"', 'id'), COALESCE((SELECT MAX("id") FROM "ambientes"), 1), (SELECT COUNT(*) > 0 FROM "ambientes"));
SELECT setval(pg_get_serial_sequence('"horario_fijo"', 'id'), COALESCE((SELECT MAX("id") FROM "horario_fijo"), 1), (SELECT COUNT(*) > 0 FROM "horario_fijo"));
SELECT setval(pg_get_serial_sequence('"reserva_ambiente"', 'id'), COALESCE((SELECT MAX("id") FROM "reserva_ambiente"), 1), (SELECT COUNT(*) > 0 FROM "reserva_ambiente"));
SELECT setval(pg_get_serial_sequence('"examenes"', 'id'), COALESCE((SELECT MAX("id") FROM "examenes"), 1), (SELECT COUNT(*) > 0 FROM "examenes"));
SELECT setval(pg_get_serial_sequence('"cargas_estudiantes"', 'id'), COALESCE((SELECT MAX("id") FROM "cargas_estudiantes"), 1), (SELECT COUNT(*) > 0 FROM "cargas_estudiantes"));
SELECT setval(pg_get_serial_sequence('"estudiantes"', 'id'), COALESCE((SELECT MAX("id") FROM "estudiantes"), 1), (SELECT COUNT(*) > 0 FROM "estudiantes"));
SELECT setval(pg_get_serial_sequence('"fotos_estudiante"', 'id'), COALESCE((SELECT MAX("id") FROM "fotos_estudiante"), 1), (SELECT COUNT(*) > 0 FROM "fotos_estudiante"));
SELECT setval(pg_get_serial_sequence('"codigos_qr"', 'id'), COALESCE((SELECT MAX("id") FROM "codigos_qr"), 1), (SELECT COUNT(*) > 0 FROM "codigos_qr"));
SELECT setval(pg_get_serial_sequence('"ingresos"', 'id'), COALESCE((SELECT MAX("id") FROM "ingresos"), 1), (SELECT COUNT(*) > 0 FROM "ingresos"));
SELECT setval(pg_get_serial_sequence('"docente_colaborador"', 'id'), COALESCE((SELECT MAX("id") FROM "docente_colaborador"), 1), (SELECT COUNT(*) > 0 FROM "docente_colaborador"));
SELECT setval(pg_get_serial_sequence('"examen_controlador"', 'id'), COALESCE((SELECT MAX("id") FROM "examen_controlador"), 1), (SELECT COUNT(*) > 0 FROM "examen_controlador"));
SELECT setval(pg_get_serial_sequence('"incidencia_ingreso"', 'id'), COALESCE((SELECT MAX("id") FROM "incidencia_ingreso"), 1), (SELECT COUNT(*) > 0 FROM "incidencia_ingreso"));
SELECT setval(pg_get_serial_sequence('"token_recuperacion"', 'id'), COALESCE((SELECT MAX("id") FROM "token_recuperacion"), 1), (SELECT COUNT(*) > 0 FROM "token_recuperacion"));
SELECT setval(pg_get_serial_sequence('"restauraciones_respaldo"', 'id'), COALESCE((SELECT MAX("id") FROM "restauraciones_respaldo"), 1), (SELECT COUNT(*) > 0 FROM "restauraciones_respaldo"));
SELECT setval(pg_get_serial_sequence('"bitacora_auditoria"', 'id'), COALESCE((SELECT MAX("id") FROM "bitacora_auditoria"), 1), (SELECT COUNT(*) > 0 FROM "bitacora_auditoria"));
SELECT setval(pg_get_serial_sequence('"expulsion"', 'id'), COALESCE((SELECT MAX("id") FROM "expulsion"), 1), (SELECT COUNT(*) > 0 FROM "expulsion"));
SELECT setval(pg_get_serial_sequence('"archivo_registros_hu21"', 'id'), COALESCE((SELECT MAX("id") FROM "archivo_registros_hu21"), 1), (SELECT COUNT(*) > 0 FROM "archivo_registros_hu21"));

INSERT INTO "programacion_respaldos" ("id") VALUES (1) ON CONFLICT ("id") DO NOTHING;

INSERT INTO "modulos" ("nombre", "activo") VALUES ('Usuarios', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Roles', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Examenes', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Estudiantes', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Auditoria', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Ambientes', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Portal Estudiante', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Control de ingreso', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Registro de ingresos', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Incidencias', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Colaboradores', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Expulsiones', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Ingresos', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Observaciones', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "modulos" ("nombre", "activo") VALUES ('Casos Excepcionales', true) ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'usuarios.ver', 'Ver listado de usuarios'
FROM "modulos" m WHERE m."nombre" = 'Usuarios'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'usuarios.crear', 'Crear nuevos usuarios'
FROM "modulos" m WHERE m."nombre" = 'Usuarios'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'usuarios.editar', 'Editar usuarios existentes'
FROM "modulos" m WHERE m."nombre" = 'Usuarios'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'usuarios.desactivar', 'Desactivar/dar de baja usuarios'
FROM "modulos" m WHERE m."nombre" = 'Usuarios'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'roles.ver', 'Ver listado de roles'
FROM "modulos" m WHERE m."nombre" = 'Roles'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'roles.crear', 'Crear nuevos roles'
FROM "modulos" m WHERE m."nombre" = 'Roles'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'roles.editar', 'Editar roles existentes'
FROM "modulos" m WHERE m."nombre" = 'Roles'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'roles.eliminar', 'Eliminar roles dinamicos'
FROM "modulos" m WHERE m."nombre" = 'Roles'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'examenes.ver', 'Ver listado de examenes'
FROM "modulos" m WHERE m."nombre" = 'Examenes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'examenes.crear', 'Crear nuevos examenes'
FROM "modulos" m WHERE m."nombre" = 'Examenes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'examenes.editar', 'Editar examenes'
FROM "modulos" m WHERE m."nombre" = 'Examenes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'examenes.eliminar', 'Eliminar examenes'
FROM "modulos" m WHERE m."nombre" = 'Examenes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'estudiantes.ver', 'Ver listado de estudiantes'
FROM "modulos" m WHERE m."nombre" = 'Estudiantes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'estudiantes.cargar', 'Cargar padron de estudiantes'
FROM "modulos" m WHERE m."nombre" = 'Estudiantes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'estudiantes.habilitar', 'Habilitar/inhabilitar estudiantes'
FROM "modulos" m WHERE m."nombre" = 'Estudiantes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'auditoria.ver', 'Ver bitacora de auditoria'
FROM "modulos" m WHERE m."nombre" = 'Auditoria'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'ambientes.ver', 'Ver listado de ambientes'
FROM "modulos" m WHERE m."nombre" = 'Ambientes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'ambientes.editar', 'Editar ambientes (Admin)'
FROM "modulos" m WHERE m."nombre" = 'Ambientes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'ambientes.registrar_reserva', 'Registrar reserva de ambiente (Docente)'
FROM "modulos" m WHERE m."nombre" = 'Ambientes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'ambientes.cancelar_reserva', 'Cancelar reserva de ambiente (Docente)'
FROM "modulos" m WHERE m."nombre" = 'Ambientes'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'portal_estudiante.ver_examenes', 'Ver examenes habilitados (Estudiante)'
FROM "modulos" m WHERE m."nombre" = 'Portal Estudiante'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'portal_estudiante.generar_qr', 'Generar codigo QR de ingreso (Estudiante)'
FROM "modulos" m WHERE m."nombre" = 'Portal Estudiante'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'control_ingreso.ver_examenes_asignados', 'Ver examenes asignados (Control)'
FROM "modulos" m WHERE m."nombre" = 'Control de ingreso'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'control_ingreso.escanear_qr', 'Escanear QR de estudiantes (Control)'
FROM "modulos" m WHERE m."nombre" = 'Control de ingreso'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'control_ingreso.registro_manual', 'Registro manual de ingreso (Control)'
FROM "modulos" m WHERE m."nombre" = 'Control de ingreso'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'registro_ingresos.ver', 'Ver lista de ingresos del examen'
FROM "modulos" m WHERE m."nombre" = 'Registro de ingresos'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'incidencias.ver', 'Ver incidencias del examen'
FROM "modulos" m WHERE m."nombre" = 'Incidencias'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'incidencias.registrar', 'Registrar incidencias de ingreso'
FROM "modulos" m WHERE m."nombre" = 'Incidencias'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'colaboradores.ver', 'Ver nomina de colaboradores (Docente)'
FROM "modulos" m WHERE m."nombre" = 'Colaboradores'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'colaboradores.solicitar', 'Solicitar colaborador (Docente)'
FROM "modulos" m WHERE m."nombre" = 'Colaboradores'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'colaboradores.asignar_examen', 'Asignar colaborador a examen (Docente)'
FROM "modulos" m WHERE m."nombre" = 'Colaboradores'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'colaboradores.desasignar_examen', 'Desasignar colaborador de examen (Docente)'
FROM "modulos" m WHERE m."nombre" = 'Colaboradores'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'colaboradores.dar_de_baja', 'Dar de baja colaborador de la nomina (Docente)'
FROM "modulos" m WHERE m."nombre" = 'Colaboradores'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'colaboradores.ver_solicitudes', 'Ver solicitudes de colaboracion (Administrador)'
FROM "modulos" m WHERE m."nombre" = 'Colaboradores'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'colaboradores.aprobar', 'Aprobar/rechazar solicitudes (Administrador)'
FROM "modulos" m WHERE m."nombre" = 'Colaboradores'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'expulsiones.ver', 'Ver expulsiones de estudiantes'
FROM "modulos" m WHERE m."nombre" = 'Expulsiones'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'expulsiones.registrar', 'Registrar expulsion de estudiante'
FROM "modulos" m WHERE m."nombre" = 'Expulsiones'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'ingresos.descargar_reporte', 'Descargar reporte de ingresos del examen (HU17)'
FROM "modulos" m WHERE m."nombre" = 'Ingresos'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'observaciones.descargar_reporte', 'Descargar reporte de observaciones del examen (HU18)'
FROM "modulos" m WHERE m."nombre" = 'Observaciones'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "permisos" ("modulo_id", "clave", "descripcion")
SELECT m."id", 'casos_excepcionales.registrar', 'Registrar ingreso por caso excepcional (HU20)'
FROM "modulos" m WHERE m."nombre" = 'Casos Excepcionales'
ON CONFLICT ("clave") DO NOTHING;
INSERT INTO "roles" ("id", "nombre", "descripcion", "es_plantilla")
SELECT 1, 'Administrador Total', 'Control total del sistema ExaControl UMSS', false
WHERE NOT EXISTS (SELECT 1 FROM "roles" WHERE "id" = 1 OR "nombre" = 'Administrador Total');
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'usuarios.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'usuarios.crear'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'usuarios.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'usuarios.desactivar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'roles.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'roles.crear'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'roles.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'roles.eliminar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'examenes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'examenes.crear'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'examenes.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'examenes.eliminar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'estudiantes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'estudiantes.cargar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'estudiantes.habilitar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'auditoria.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'ambientes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'ambientes.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'ambientes.registrar_reserva'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'ambientes.cancelar_reserva'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'portal_estudiante.ver_examenes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'portal_estudiante.generar_qr'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'control_ingreso.ver_examenes_asignados'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'control_ingreso.escanear_qr'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'control_ingreso.registro_manual'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'registro_ingresos.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'incidencias.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'incidencias.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'colaboradores.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'colaboradores.solicitar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'colaboradores.asignar_examen'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'colaboradores.desasignar_examen'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'colaboradores.dar_de_baja'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'colaboradores.ver_solicitudes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'colaboradores.aprobar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'expulsiones.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'expulsiones.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'ingresos.descargar_reporte'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'observaciones.descargar_reporte'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador Total' AND pe."clave" = 'casos_excepcionales.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Usuarios'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Roles'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Examenes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Estudiantes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Auditoria'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Ambientes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Portal Estudiante'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Control de ingreso'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Registro de ingresos'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Incidencias'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Colaboradores'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Expulsiones'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Ingresos'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Observaciones'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador Total' AND mo."nombre" = 'Casos Excepcionales'
ON CONFLICT DO NOTHING;
INSERT INTO "roles" ("id", "nombre", "descripcion", "es_plantilla")
SELECT 2, 'Docente', 'Docente universitario con acceso a sus propios exámenes', true
WHERE NOT EXISTS (SELECT 1 FROM "roles" WHERE "id" = 2 OR "nombre" = 'Docente');
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'examenes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'examenes.crear'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'examenes.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'examenes.eliminar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'estudiantes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'estudiantes.cargar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'estudiantes.habilitar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'ambientes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'ambientes.registrar_reserva'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'ambientes.cancelar_reserva'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'colaboradores.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'colaboradores.solicitar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'colaboradores.asignar_examen'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'colaboradores.desasignar_examen'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'colaboradores.dar_de_baja'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'registro_ingresos.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'incidencias.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'expulsiones.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'expulsiones.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'ingresos.descargar_reporte'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'observaciones.descargar_reporte'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Docente' AND pe."clave" = 'casos_excepcionales.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Examenes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Estudiantes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Ambientes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Colaboradores'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Registro de ingresos'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Incidencias'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Expulsiones'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Ingresos'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Observaciones'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Docente' AND mo."nombre" = 'Casos Excepcionales'
ON CONFLICT DO NOTHING;
INSERT INTO "roles" ("id", "nombre", "descripcion", "es_plantilla")
SELECT 3, 'Personal de control', 'Personal de control de ingreso en exámenes', true
WHERE NOT EXISTS (SELECT 1 FROM "roles" WHERE "id" = 3 OR "nombre" = 'Personal de control');
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Personal de control' AND pe."clave" = 'control_ingreso.ver_examenes_asignados'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Personal de control' AND pe."clave" = 'control_ingreso.escanear_qr'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Personal de control' AND pe."clave" = 'control_ingreso.registro_manual'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Personal de control' AND pe."clave" = 'registro_ingresos.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Personal de control' AND pe."clave" = 'incidencias.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Personal de control' AND pe."clave" = 'incidencias.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Personal de control' AND mo."nombre" = 'Control de ingreso'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Personal de control' AND mo."nombre" = 'Registro de ingresos'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Personal de control' AND mo."nombre" = 'Incidencias'
ON CONFLICT DO NOTHING;
INSERT INTO "roles" ("id", "nombre", "descripcion", "es_plantilla")
SELECT 4, 'Administrador', 'Gestión operativa del sistema ExaControl', true
WHERE NOT EXISTS (SELECT 1 FROM "roles" WHERE "id" = 4 OR "nombre" = 'Administrador');
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'usuarios.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'usuarios.crear'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'usuarios.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'usuarios.desactivar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'roles.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'roles.crear'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'roles.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'roles.eliminar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'examenes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'examenes.crear'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'examenes.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'examenes.eliminar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'estudiantes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'estudiantes.cargar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'estudiantes.habilitar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'auditoria.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'ambientes.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'ambientes.editar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'ambientes.registrar_reserva'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'ambientes.cancelar_reserva'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'portal_estudiante.ver_examenes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'portal_estudiante.generar_qr'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'control_ingreso.ver_examenes_asignados'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'control_ingreso.escanear_qr'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'control_ingreso.registro_manual'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'registro_ingresos.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'incidencias.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'incidencias.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'colaboradores.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'colaboradores.solicitar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'colaboradores.asignar_examen'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'colaboradores.desasignar_examen'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'colaboradores.dar_de_baja'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'colaboradores.ver_solicitudes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'colaboradores.aprobar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'expulsiones.ver'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'expulsiones.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'ingresos.descargar_reporte'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'observaciones.descargar_reporte'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Administrador' AND pe."clave" = 'casos_excepcionales.registrar'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Usuarios'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Roles'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Examenes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Estudiantes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Auditoria'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Ambientes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Portal Estudiante'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Control de ingreso'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Registro de ingresos'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Incidencias'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Colaboradores'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Expulsiones'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Ingresos'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Observaciones'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Administrador' AND mo."nombre" = 'Casos Excepcionales'
ON CONFLICT DO NOTHING;
INSERT INTO "roles" ("id", "nombre", "descripcion", "es_plantilla")
SELECT 5, 'Estudiante', 'Acceso al portal estudiantil', true
WHERE NOT EXISTS (SELECT 1 FROM "roles" WHERE "id" = 5 OR "nombre" = 'Estudiante');
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Estudiante' AND pe."clave" = 'portal_estudiante.ver_examenes'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_permiso" ("rol_id", "permiso_id")
SELECT ro."id", pe."id" FROM "roles" ro, "permisos" pe
WHERE ro."nombre" = 'Estudiante' AND pe."clave" = 'portal_estudiante.generar_qr'
ON CONFLICT DO NOTHING;
INSERT INTO "rol_modulo" ("rol_id", "modulo_id")
SELECT ro."id", mo."id" FROM "roles" ro, "modulos" mo
WHERE ro."nombre" = 'Estudiante' AND mo."nombre" = 'Portal Estudiante'
ON CONFLICT DO NOTHING;

UPDATE "usuarios"
SET "password_hash" = '$2b$10$C1/1vWq1u7FzkCtVWHahaONlI5wLdMp7UzXC0Iu./.feaYjsQuLa2', "deleted_at" = NULL
WHERE "email" = 'admin@exacontrol.com';

INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
SELECT 'Admin', 'ExaControl', 'admin@exacontrol.com', '$2b$10$C1/1vWq1u7FzkCtVWHahaONlI5wLdMp7UzXC0Iu./.feaYjsQuLa2', false, false
WHERE NOT EXISTS (SELECT 1 FROM "usuarios" WHERE "email" = 'admin@exacontrol.com');

INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'admin@exacontrol.com' AND r."nombre" = 'Administrador Total'
ON CONFLICT DO NOTHING;

INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 1', '06:45:00'::time, '08:15:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 1');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 2', '08:15:00'::time, '09:45:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 2');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 3', '09:45:00'::time, '11:15:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 3');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 4', '11:15:00'::time, '12:45:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 4');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 5', '12:45:00'::time, '14:15:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 5');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 6', '14:15:00'::time, '15:45:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 6');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 7', '15:45:00'::time, '17:15:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 7');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 8', '17:15:00'::time, '18:45:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 8');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 9', '18:45:00'::time, '20:15:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 9');
INSERT INTO "horario_fijo" ("periodo_nombre", "hora_ini", "hora_fin")
SELECT 'Periodo 10', '20:15:00'::time, '21:45:00'::time
WHERE NOT EXISTS (SELECT 1 FROM "horario_fijo" WHERE "periodo_nombre" = 'Periodo 10');
INSERT INTO "tipo_aula" ("nombre") SELECT 'Aula' WHERE NOT EXISTS (SELECT 1 FROM "tipo_aula" WHERE "nombre" = 'Aula');
INSERT INTO "tipo_aula" ("nombre") SELECT 'Laboratorio' WHERE NOT EXISTS (SELECT 1 FROM "tipo_aula" WHERE "nombre" = 'Laboratorio');
INSERT INTO "tipo_aula" ("nombre") SELECT 'Auditorio' WHERE NOT EXISTS (SELECT 1 FROM "tipo_aula" WHERE "nombre" = 'Auditorio');
INSERT INTO "tipo_aula" ("nombre") SELECT 'Sala de conferencias' WHERE NOT EXISTS (SELECT 1 FROM "tipo_aula" WHERE "nombre" = 'Sala de conferencias');
INSERT INTO "facultades" ("nombre") VALUES ('Facultad de Ciencias y Tecnología (FCyT)') ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Laboratorio Informática 1 (FCyT)', 40, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Laboratorio'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Laboratorio Informática 1 (FCyT)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Laboratorio Informática 2 (FCyT)', 40, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Laboratorio'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Laboratorio Informática 2 (FCyT)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula A-101 (FCyT)', 60, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula A-101 (FCyT)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula A-102 (FCyT)', 60, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula A-102 (FCyT)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula B-201 (FCyT)', 80, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula B-201 (FCyT)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula B-202 (FCyT)', 80, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula B-202 (FCyT)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Auditorio FCyT', 200, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Auditorio'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Auditorio FCyT' AND a."id_facultad" = f."id");
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Ingeniería de Sistemas' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Ingeniería de Sistemas' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ALG', 'Algoritmos y Programación'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ALG');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ALG'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'BD1', 'Bases de Datos I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'BD1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'BD1'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'BD2', 'Bases de Datos II'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'BD2');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'BD2'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ISW1', 'Ingeniería de Software I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ISW1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ISW1'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ISW2', 'Ingeniería de Software II'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ISW2');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ISW2'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'SO', 'Sistemas Operativos'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'SO');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'SO'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'REDES', 'Redes de Computadoras'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'REDES');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'REDES'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'IA1', 'Inteligencia Artificial I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'IA1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'IA1'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CALCI', 'Cálculo I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CALCI');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CALCI'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CALCII', 'Cálculo II'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CALCII');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CALCII'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ALG-LIN', 'Álgebra Lineal'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ALG-LIN');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ALG-LIN'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PROB', 'Probabilidad y Estadística'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PROB');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PROB'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería de Sistemas'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Ingeniería Informática' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Ingeniería Informática' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PROG-F', 'Programación Funcional'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PROG-F');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PROG-F'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PROG-W', 'Programación Web'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PROG-W');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PROG-W'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'SI1', 'Sistemas de Información I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'SI1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'SI1'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'SI2', 'Sistemas de Información II'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'SI2');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'SI2'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'IA2', 'Inteligencia Artificial II'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'IA2');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'IA2'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CD', 'Ciencia de Datos'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CD');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CD'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ML', 'Machine Learning'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ML');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ML'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ARQ-SW', 'Arquitectura de Software'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ARQ-SW');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ARQ-SW'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CALCI', 'Cálculo I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CALCI');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CALCI'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'BD1', 'Bases de Datos I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'BD1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'BD1'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Informática'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Ingeniería Civil' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Ingeniería Civil' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'EST1', 'Estática'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'EST1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'EST1'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Civil'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'DIN', 'Dinámica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'DIN');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'DIN'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Civil'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'HORMIG', 'Hormigón Armado'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'HORMIG');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'HORMIG'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Civil'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'HIDRO', 'Hidráulica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'HIDRO');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'HIDRO'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Civil'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'SUELOS', 'Mecánica de Suelos'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'SUELOS');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'SUELOS'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Civil'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CALCI', 'Cálculo I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CALCI');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CALCI'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Civil'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CALCII', 'Cálculo II'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CALCII');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CALCII'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Civil'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Ingeniería Electrónica' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Ingeniería Electrónica' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CIR1', 'Circuitos Eléctricos I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CIR1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CIR1'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Electrónica'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ELECT', 'Electrónica Analógica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ELECT');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ELECT'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Electrónica'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'DIGI', 'Electrónica Digital'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'DIGI');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'DIGI'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Electrónica'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'MICRO', 'Microprocesadores'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'MICRO');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'MICRO'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Electrónica'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CTRL', 'Control Automático'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CTRL');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CTRL'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Electrónica'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Ingeniería Química' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Ingeniería Química' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'QIM-ORG', 'Química Orgánica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'QIM-ORG');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'QIM-ORG'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Química'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'QIM-ING', 'Química Inorgánica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'QIM-ING');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'QIM-ING'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Química'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'TERM', 'Termodinámica Química'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'TERM');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'TERM'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Química'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'OP-UNIT', 'Operaciones Unitarias'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'OP-UNIT');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'OP-UNIT'
WHERE f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."nombre" = 'Ingeniería Química'
ON CONFLICT DO NOTHING;
INSERT INTO "facultades" ("nombre") VALUES ('Facultad de Ciencias Económicas (FCE)') ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula 101 (FCE)', 70, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula 101 (FCE)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula 102 (FCE)', 70, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula 102 (FCE)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Sala de Cómputo FCE', 35, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Laboratorio'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Sala de Cómputo FCE' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Auditorio FCE', 180, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Auditorio'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Auditorio FCE' AND a."id_facultad" = f."id");
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Administración de Empresas' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Administración de Empresas' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ADM1', 'Administración I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ADM1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ADM1'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Administración de Empresas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ADM2', 'Administración II'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ADM2');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ADM2'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Administración de Empresas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CONT1', 'Contabilidad General'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CONT1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CONT1'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Administración de Empresas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'MKTG', 'Fundamentos de Marketing'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'MKTG');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'MKTG'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Administración de Empresas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ECON-MICR', 'Microeconomía'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ECON-MICR');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ECON-MICR'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Administración de Empresas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ECON-MACR', 'Macroeconomía'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ECON-MACR');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ECON-MACR'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Administración de Empresas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'FIN', 'Finanzas Empresariales'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'FIN');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'FIN'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Administración de Empresas'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Contaduría Pública' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Contaduría Pública' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CONT1', 'Contabilidad General'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CONT1');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CONT1'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Contaduría Pública'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CONT2', 'Contabilidad de Costos'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CONT2');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CONT2'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Contaduría Pública'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'IMP', 'Tributación y Derecho Tributario'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'IMP');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'IMP'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Contaduría Pública'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'AUD', 'Auditoría Financiera'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'AUD');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'AUD'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Contaduría Pública'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CONT-PUB', 'Contabilidad Gubernamental'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CONT-PUB');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CONT-PUB'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Contaduría Pública'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Economía' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Economía' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ECON-MICR', 'Microeconomía'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ECON-MICR');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ECON-MICR'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Economía'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ECON-MACR', 'Macroeconomía'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ECON-MACR');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ECON-MACR'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Economía'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ECON-INT', 'Economía Internacional'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ECON-INT');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ECON-INT'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Economía'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'MAT-ECO', 'Matemáticas para Economistas'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'MAT-ECO');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'MAT-ECO'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Economía'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ECON-DES', 'Economía del Desarrollo'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ECON-DES');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ECON-DES'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Economía'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Ingeniería Comercial' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Ingeniería Comercial' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'LOG', 'Logística y Cadena de Suministro'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'LOG');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'LOG'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Ingeniería Comercial'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'COM-INT', 'Comercio Internacional'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'COM-INT');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'COM-INT'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Ingeniería Comercial'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'MKTG', 'Fundamentos de Marketing'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'MKTG');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'MKTG'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Ingeniería Comercial'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'NEGOC', 'Negociación Empresarial'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'NEGOC');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'NEGOC'
WHERE f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."nombre" = 'Ingeniería Comercial'
ON CONFLICT DO NOTHING;
INSERT INTO "facultades" ("nombre") VALUES ('Facultad de Humanidades y Ciencias de la Educación (FHCE)') ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula 201 (FHCE)', 50, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula 201 (FHCE)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula 202 (FHCE)', 50, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula 202 (FHCE)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Laboratorio de Psicología (FHCE)', 25, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Laboratorio'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Laboratorio de Psicología (FHCE)' AND a."id_facultad" = f."id");
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Psicología' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Psicología' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PSI-GEN', 'Psicología General'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PSI-GEN');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PSI-GEN'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Psicología'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PSI-SOC', 'Psicología Social'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PSI-SOC');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PSI-SOC'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Psicología'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PSI-CLIN', 'Psicología Clínica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PSI-CLIN');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PSI-CLIN'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Psicología'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PSI-EDU', 'Psicología Educativa'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PSI-EDU');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PSI-EDU'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Psicología'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'NEURO', 'Neuropsicología'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'NEURO');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'NEURO'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Psicología'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'EVAL-PSI', 'Evaluación Psicológica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'EVAL-PSI');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'EVAL-PSI'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Psicología'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Comunicación Social' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Comunicación Social' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'COM-TH', 'Teorías de la Comunicación'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'COM-TH');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'COM-TH'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Comunicación Social'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PERIOD', 'Periodismo Digital'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PERIOD');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PERIOD'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Comunicación Social'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PUBLI', 'Publicidad y Propaganda'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PUBLI');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PUBLI'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Comunicación Social'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'RAD-TV', 'Producción Radial y Televisiva'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'RAD-TV');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'RAD-TV'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Comunicación Social'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Ciencias de la Educación' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Ciencias de la Educación' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PED', 'Pedagogía General'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PED');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PED'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Ciencias de la Educación'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'DID', 'Didáctica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'DID');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'DID'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Ciencias de la Educación'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'EVAL-EDU', 'Evaluación Educativa'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'EVAL-EDU');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'EVAL-EDU'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Ciencias de la Educación'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'CUR', 'Currículo y Planificación'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'CUR');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'CUR'
WHERE f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."nombre" = 'Ciencias de la Educación'
ON CONFLICT DO NOTHING;
INSERT INTO "facultades" ("nombre") VALUES ('Facultad de Ciencias Jurídicas y Políticas (FCJP)') ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula 301 (FCJP)', 90, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula 301 (FCJP)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula 302 (FCJP)', 90, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula 302 (FCJP)' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Sala de Simulación Jurídica (FCJP)', 40, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Laboratorio'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Sala de Simulación Jurídica (FCJP)' AND a."id_facultad" = f."id");
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Derecho' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Derecho' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'DER-CIV', 'Derecho Civil I'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'DER-CIV');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'DER-CIV'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Derecho'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'DER-PEN', 'Derecho Penal'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'DER-PEN');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'DER-PEN'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Derecho'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'DER-CON', 'Derecho Constitucional'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'DER-CON');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'DER-CON'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Derecho'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'DER-LAB', 'Derecho Laboral'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'DER-LAB');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'DER-LAB'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Derecho'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'DER-COM', 'Derecho Comercial'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'DER-COM');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'DER-COM'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Derecho'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PROCE', 'Derecho Procesal Civil'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PROCE');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PROCE'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Derecho'
ON CONFLICT DO NOTHING;
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Ciencias Políticas' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Ciencias Políticas' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'POL-TH', 'Teoría Política'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'POL-TH');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'POL-TH'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Ciencias Políticas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'REL-INT', 'Relaciones Internacionales'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'REL-INT');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'REL-INT'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Ciencias Políticas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'POL-BOL', 'Política Boliviana'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'POL-BOL');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'POL-BOL'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Ciencias Políticas'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ADM-PUB', 'Administración Pública'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ADM-PUB');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ADM-PUB'
WHERE f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."nombre" = 'Ciencias Políticas'
ON CONFLICT DO NOTHING;
INSERT INTO "facultades" ("nombre") VALUES ('Facultad de Medicina (FM)') ON CONFLICT ("nombre") DO NOTHING;
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula Magna FM', 300, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Auditorio'
WHERE f."nombre" = 'Facultad de Medicina (FM)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula Magna FM' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Laboratorio Anatomía FM', 30, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Laboratorio'
WHERE f."nombre" = 'Facultad de Medicina (FM)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Laboratorio Anatomía FM' AND a."id_facultad" = f."id");
INSERT INTO "ambientes" ("nombre", "capacidad", "id_facultad", "id_tipoAula", "estadoAula")
SELECT 'Aula A FM', 100, f."id", t."id", 'DISPONIBLE'::"EstadoAula"
FROM "facultades" f LEFT JOIN "tipo_aula" t ON t."nombre" = 'Aula'
WHERE f."nombre" = 'Facultad de Medicina (FM)'
  AND NOT EXISTS (SELECT 1 FROM "ambientes" a WHERE a."nombre" = 'Aula A FM' AND a."id_facultad" = f."id");
INSERT INTO "carreras" ("id_facultad", "nombre")
SELECT f."id", 'Medicina' FROM "facultades" f
WHERE f."nombre" = 'Facultad de Medicina (FM)'
  AND NOT EXISTS (SELECT 1 FROM "carreras" c WHERE c."nombre" = 'Medicina' AND c."id_facultad" = f."id");
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'ANAT', 'Anatomía Humana'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'ANAT');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'ANAT'
WHERE f."nombre" = 'Facultad de Medicina (FM)' AND c."nombre" = 'Medicina'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'FISIOL', 'Fisiología'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'FISIOL');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'FISIOL'
WHERE f."nombre" = 'Facultad de Medicina (FM)' AND c."nombre" = 'Medicina'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'BIOQUIM', 'Bioquímica'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'BIOQUIM');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'BIOQUIM'
WHERE f."nombre" = 'Facultad de Medicina (FM)' AND c."nombre" = 'Medicina'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'PATOL', 'Patología General'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'PATOL');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'PATOL'
WHERE f."nombre" = 'Facultad de Medicina (FM)' AND c."nombre" = 'Medicina'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'FARMA', 'Farmacología'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'FARMA');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'FARMA'
WHERE f."nombre" = 'Facultad de Medicina (FM)' AND c."nombre" = 'Medicina'
ON CONFLICT DO NOTHING;
INSERT INTO "materias" ("sigla", "nombre")
SELECT 'MED-INT', 'Medicina Interna'
WHERE NOT EXISTS (SELECT 1 FROM "materias" m WHERE m."sigla" = 'MED-INT');
INSERT INTO "carrera_materia" ("id_carrera", "id_materia")
SELECT c."id", m."id"
FROM "carreras" c
JOIN "facultades" f ON f."id" = c."id_facultad"
JOIN "materias" m ON m."sigla" = 'MED-INT'
WHERE f."nombre" = 'Facultad de Medicina (FM)' AND c."nombre" = 'Medicina'
ON CONFLICT DO NOTHING;
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Vladimir', 'Costas Cuba', 'vl.costas@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'vl.costas@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'vl.costas@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."id_facultad" = f."id" AND c."nombre" = 'Ingeniería de Sistemas'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'vl.costas@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."id_facultad" = f."id" AND c."nombre" = 'Ingeniería Informática'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Miriam', 'Morales Serrudo', 'mi.morales@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'mi.morales@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'mi.morales@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."id_facultad" = f."id" AND c."nombre" = 'Ingeniería de Sistemas'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Edgar', 'Flores Tola', 'ed.flores@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'ed.flores@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'ed.flores@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."id_facultad" = f."id" AND c."nombre" = 'Ingeniería de Sistemas'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'ed.flores@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."id_facultad" = f."id" AND c."nombre" = 'Ingeniería Informática'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Rosario', 'Arteaga Uzquiano', 'ro.arteaga@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'ro.arteaga@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'ro.arteaga@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."id_facultad" = f."id" AND c."nombre" = 'Ingeniería de Sistemas'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Carlos', 'Peñaranda Flores', 'ca.penaranda@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'ca.penaranda@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'ca.penaranda@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias y Tecnología (FCyT)' AND c."id_facultad" = f."id" AND c."nombre" = 'Ingeniería Informática'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Patricia', 'Burgoa Tarifa', 'pa.burgoa@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'pa.burgoa@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'pa.burgoa@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."id_facultad" = f."id" AND c."nombre" = 'Administración de Empresas'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Marco', 'Quiroga Villanueva', 'ma.quiroga@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'ma.quiroga@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'ma.quiroga@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."id_facultad" = f."id" AND c."nombre" = 'Contaduría Pública'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'ma.quiroga@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias Económicas (FCE)' AND c."id_facultad" = f."id" AND c."nombre" = 'Economía'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Ana', 'Sejas Mendivil', 'an.sejas@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'an.sejas@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'an.sejas@umss.edu.bo' AND f."nombre" = 'Facultad de Humanidades y Ciencias de la Educación (FHCE)' AND c."id_facultad" = f."id" AND c."nombre" = 'Psicología'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");
INSERT INTO "usuarios" ("nombre", "apellido", "email", "password_hash", "debe_cambiar_password", "debe_configurar_perfil")
VALUES ('Ramiro', 'Zapata Arce', 'ra.zapata@umss.edu.bo', '$2b$10$GTwbKPEEg0hVRkREEhmuHeS3jZJctwAgGvKgY0fVp3gyxnzLm/62a', false, false)
ON CONFLICT ("email") DO NOTHING;
INSERT INTO "usuario_rol" ("usuario_id", "rol_id")
SELECT u."id", r."id" FROM "usuarios" u, "roles" r
WHERE u."email" = 'ra.zapata@umss.edu.bo' AND r."nombre" = 'Docente'
ON CONFLICT DO NOTHING;
INSERT INTO "usuario_alcance" ("id_usuario", "id_facultad", "id_carrera")
SELECT u."id", f."id", c."id"
FROM "usuarios" u, "facultades" f, "carreras" c
WHERE u."email" = 'ra.zapata@umss.edu.bo' AND f."nombre" = 'Facultad de Ciencias Jurídicas y Políticas (FCJP)' AND c."id_facultad" = f."id" AND c."nombre" = 'Derecho'
  AND NOT EXISTS (SELECT 1 FROM "usuario_alcance" ua WHERE ua."id_usuario" = u."id" AND ua."id_facultad" = f."id" AND ua."id_carrera" = c."id");

SELECT setval(pg_get_serial_sequence('"usuarios"', 'id'), COALESCE((SELECT MAX("id") FROM "usuarios"), 1), (SELECT COUNT(*) > 0 FROM "usuarios"));
SELECT setval(pg_get_serial_sequence('"modulos"', 'id'), COALESCE((SELECT MAX("id") FROM "modulos"), 1), (SELECT COUNT(*) > 0 FROM "modulos"));
SELECT setval(pg_get_serial_sequence('"permisos"', 'id'), COALESCE((SELECT MAX("id") FROM "permisos"), 1), (SELECT COUNT(*) > 0 FROM "permisos"));
SELECT setval(pg_get_serial_sequence('"roles"', 'id'), COALESCE((SELECT MAX("id") FROM "roles"), 1), (SELECT COUNT(*) > 0 FROM "roles"));
SELECT setval(pg_get_serial_sequence('"facultades"', 'id'), COALESCE((SELECT MAX("id") FROM "facultades"), 1), (SELECT COUNT(*) > 0 FROM "facultades"));
SELECT setval(pg_get_serial_sequence('"carreras"', 'id'), COALESCE((SELECT MAX("id") FROM "carreras"), 1), (SELECT COUNT(*) > 0 FROM "carreras"));
SELECT setval(pg_get_serial_sequence('"materias"', 'id'), COALESCE((SELECT MAX("id") FROM "materias"), 1), (SELECT COUNT(*) > 0 FROM "materias"));
SELECT setval(pg_get_serial_sequence('"usuario_alcance"', 'id'), COALESCE((SELECT MAX("id") FROM "usuario_alcance"), 1), (SELECT COUNT(*) > 0 FROM "usuario_alcance"));
SELECT setval(pg_get_serial_sequence('"tipo_aula"', 'id'), COALESCE((SELECT MAX("id") FROM "tipo_aula"), 1), (SELECT COUNT(*) > 0 FROM "tipo_aula"));
SELECT setval(pg_get_serial_sequence('"ambientes"', 'id'), COALESCE((SELECT MAX("id") FROM "ambientes"), 1), (SELECT COUNT(*) > 0 FROM "ambientes"));
SELECT setval(pg_get_serial_sequence('"horario_fijo"', 'id'), COALESCE((SELECT MAX("id") FROM "horario_fijo"), 1), (SELECT COUNT(*) > 0 FROM "horario_fijo"));
SELECT setval(pg_get_serial_sequence('"reserva_ambiente"', 'id'), COALESCE((SELECT MAX("id") FROM "reserva_ambiente"), 1), (SELECT COUNT(*) > 0 FROM "reserva_ambiente"));
SELECT setval(pg_get_serial_sequence('"examenes"', 'id'), COALESCE((SELECT MAX("id") FROM "examenes"), 1), (SELECT COUNT(*) > 0 FROM "examenes"));
SELECT setval(pg_get_serial_sequence('"cargas_estudiantes"', 'id'), COALESCE((SELECT MAX("id") FROM "cargas_estudiantes"), 1), (SELECT COUNT(*) > 0 FROM "cargas_estudiantes"));
SELECT setval(pg_get_serial_sequence('"estudiantes"', 'id'), COALESCE((SELECT MAX("id") FROM "estudiantes"), 1), (SELECT COUNT(*) > 0 FROM "estudiantes"));
SELECT setval(pg_get_serial_sequence('"fotos_estudiante"', 'id'), COALESCE((SELECT MAX("id") FROM "fotos_estudiante"), 1), (SELECT COUNT(*) > 0 FROM "fotos_estudiante"));
SELECT setval(pg_get_serial_sequence('"codigos_qr"', 'id'), COALESCE((SELECT MAX("id") FROM "codigos_qr"), 1), (SELECT COUNT(*) > 0 FROM "codigos_qr"));
SELECT setval(pg_get_serial_sequence('"ingresos"', 'id'), COALESCE((SELECT MAX("id") FROM "ingresos"), 1), (SELECT COUNT(*) > 0 FROM "ingresos"));
SELECT setval(pg_get_serial_sequence('"docente_colaborador"', 'id'), COALESCE((SELECT MAX("id") FROM "docente_colaborador"), 1), (SELECT COUNT(*) > 0 FROM "docente_colaborador"));
SELECT setval(pg_get_serial_sequence('"examen_controlador"', 'id'), COALESCE((SELECT MAX("id") FROM "examen_controlador"), 1), (SELECT COUNT(*) > 0 FROM "examen_controlador"));
SELECT setval(pg_get_serial_sequence('"incidencia_ingreso"', 'id'), COALESCE((SELECT MAX("id") FROM "incidencia_ingreso"), 1), (SELECT COUNT(*) > 0 FROM "incidencia_ingreso"));
SELECT setval(pg_get_serial_sequence('"token_recuperacion"', 'id'), COALESCE((SELECT MAX("id") FROM "token_recuperacion"), 1), (SELECT COUNT(*) > 0 FROM "token_recuperacion"));
SELECT setval(pg_get_serial_sequence('"restauraciones_respaldo"', 'id'), COALESCE((SELECT MAX("id") FROM "restauraciones_respaldo"), 1), (SELECT COUNT(*) > 0 FROM "restauraciones_respaldo"));
SELECT setval(pg_get_serial_sequence('"bitacora_auditoria"', 'id'), COALESCE((SELECT MAX("id") FROM "bitacora_auditoria"), 1), (SELECT COUNT(*) > 0 FROM "bitacora_auditoria"));
SELECT setval(pg_get_serial_sequence('"expulsion"', 'id'), COALESCE((SELECT MAX("id") FROM "expulsion"), 1), (SELECT COUNT(*) > 0 FROM "expulsion"));
SELECT setval(pg_get_serial_sequence('"archivo_registros_hu21"', 'id'), COALESCE((SELECT MAX("id") FROM "archivo_registros_hu21"), 1), (SELECT COUNT(*) > 0 FROM "archivo_registros_hu21"));
