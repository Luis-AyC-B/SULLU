--
-- PostgreSQL database dump
--

-- Dumped from database version 13.3
-- Dumped by pg_dump version 13.3

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: EstadoAula; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."EstadoAula" AS ENUM (
    'DISPONIBLE',
    'RESERVADO',
    'MANTENIMIENTO',
    'INHABILITADO',
    'EN_REMODELACION'
);


--
-- Name: EstadoExamen; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."EstadoExamen" AS ENUM (
    'PROGRAMADO',
    'EN_CURSO',
    'FINALIZADO',
    'CANCELADO'
);


--
-- Name: EstadoReserva; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."EstadoReserva" AS ENUM (
    'RESERVADO',
    'CANCELADO',
    'FINALIZADO'
);


--
-- Name: EstadoSolicitud; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."EstadoSolicitud" AS ENUM (
    'PENDIENTE',
    'APROBADO',
    'RECHAZADO',
    'INACTIVO'
);


--
-- Name: TipoIncidencia; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public."TipoIncidencia" AS ENUM (
    'NO_HABILITADO',
    'NO_ENCONTRADO',
    'QR_CADUCADO',
    'DOBLE_MARCACION',
    'IDENTIDAD_NO_COINCIDE',
    'QR_OTRO_EXAMEN',
    'QR_NO_VALIDO',
    'NO_LLEGO'
);


--
-- Name: caso_incidencia; Type: TYPE; Schema: public; Owner: -
--

CREATE TYPE public.caso_incidencia AS ENUM (
    'EXPULSION',
    'SUPLANTACION_IDENTIDAD',
    'AMONESTACION',
    'PROBLEMA_MEDICO',
    'RETIRO_VOLUNTARIO',
    'INCIDENCIA_TECNICA',
    'OTRO'
);


--
-- Name: auditoria_datos_seguros(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.auditoria_datos_seguros(datos jsonb) RETURNS jsonb
    LANGUAGE plpgsql IMMUTABLE
    AS $$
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
END $$;


--
-- Name: auditoria_identificar_registro(text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.auditoria_identificar_registro(tabla text, datos jsonb) RETURNS text
    LANGUAGE plpgsql STABLE
    AS $$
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
END $$;


--
-- Name: auditoria_inmutable(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.auditoria_inmutable() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  RAISE EXCEPTION 'El historial de auditoría es inmutable';
END $$;


--
-- Name: auditoria_nombre_referencia(text, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.auditoria_nombre_referencia(tabla text, identificador integer) RETURNS text
    LANGUAGE plpgsql STABLE
    AS $_$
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
END $_$;


--
-- Name: auditoria_preparar_evento(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.auditoria_preparar_evento() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
END $$;


--
-- Name: auditoria_referencias(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.auditoria_referencias(datos jsonb) RETURNS jsonb
    LANGUAGE plpgsql STABLE
    AS $_$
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
END $_$;


--
-- Name: auditoria_registrar_cambio(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.auditoria_registrar_cambio() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
  IF nuevo IS NOT NULL THEN nuevo := nuevo || jsonb_build_object('_referencias',auditoria_referencias(nuevo)); END IF;
       IF anterior IS NOT NULL THEN anterior := anterior || jsonb_build_object('_referencias',auditoria_referencias(anterior)); END IF;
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
END $$;


--
-- Name: hu21_archivar_registro(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.hu21_archivar_registro() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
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
END $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: _prisma_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public._prisma_migrations (
    id character varying(36) NOT NULL,
    checksum character varying(64) NOT NULL,
    finished_at timestamp with time zone,
    migration_name character varying(255) NOT NULL,
    logs text,
    rolled_back_at timestamp with time zone,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    applied_steps_count integer DEFAULT 0 NOT NULL
);


--
-- Name: ambientes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ambientes (
    id integer NOT NULL,
    nombre text NOT NULL,
    capacidad integer NOT NULL,
    id_facultad integer,
    "id_tipoAula" integer,
    "estadoAula" public."EstadoAula" DEFAULT 'DISPONIBLE'::public."EstadoAula" NOT NULL
);


--
-- Name: ambientes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ambientes_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ambientes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ambientes_id_seq OWNED BY public.ambientes.id;


--
-- Name: archivo_registros_hu21; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.archivo_registros_hu21 (
    id bigint NOT NULL,
    tabla_origen text NOT NULL,
    registro_clave jsonb NOT NULL,
    datos jsonb NOT NULL,
    usuario_id integer,
    usuario_nombre text NOT NULL,
    fecha_hora timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    ip_origen character varying(45)
);


--
-- Name: archivo_registros_hu21_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.archivo_registros_hu21_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: archivo_registros_hu21_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.archivo_registros_hu21_id_seq OWNED BY public.archivo_registros_hu21.id;


--
-- Name: bitacora_auditoria; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.bitacora_auditoria (
    id integer NOT NULL,
    usuario_id integer,
    accion character varying(50) NOT NULL,
    modulo character varying(50) NOT NULL,
    tabla_afectada character varying(50),
    registro_id integer,
    detalles_anterior jsonb,
    detalles_nuevo jsonb,
    ip_origen character varying(45),
    fecha_hora timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    registro_clave jsonb,
    usuario_nombre text
);


--
-- Name: bitacora_auditoria_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.bitacora_auditoria_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: bitacora_auditoria_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.bitacora_auditoria_id_seq OWNED BY public.bitacora_auditoria.id;


--
-- Name: cargas_estudiantes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cargas_estudiantes (
    id integer NOT NULL,
    archivo_nombre text NOT NULL,
    fecha_carga timestamp(3) without time zone NOT NULL,
    cargado_por integer NOT NULL,
    cantidad_registros integer NOT NULL
);


--
-- Name: cargas_estudiantes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.cargas_estudiantes_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: cargas_estudiantes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.cargas_estudiantes_id_seq OWNED BY public.cargas_estudiantes.id;


--
-- Name: carrera_materia; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.carrera_materia (
    id_carrera integer NOT NULL,
    id_materia integer NOT NULL
);


--
-- Name: carreras; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.carreras (
    id integer NOT NULL,
    id_facultad integer NOT NULL,
    nombre text NOT NULL
);


--
-- Name: carreras_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.carreras_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: carreras_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.carreras_id_seq OWNED BY public.carreras.id;


--
-- Name: codigos_qr; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.codigos_qr (
    id integer NOT NULL,
    estudiante_id integer NOT NULL,
    token text NOT NULL,
    generado_en timestamp(3) without time zone NOT NULL,
    expira_en timestamp(3) without time zone NOT NULL,
    tipo character varying(50) DEFAULT 'personal'::character varying NOT NULL,
    examen_id integer
);


--
-- Name: codigos_qr_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.codigos_qr_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: codigos_qr_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.codigos_qr_id_seq OWNED BY public.codigos_qr.id;


--
-- Name: docente_colaborador; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.docente_colaborador (
    id integer NOT NULL,
    id_docente integer NOT NULL,
    id_colaborador integer,
    estado_solicitud public."EstadoSolicitud" DEFAULT 'PENDIENTE'::public."EstadoSolicitud" NOT NULL,
    aprobado_por integer,
    fecha_solicitud timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    fecha_respuesta timestamp without time zone,
    correo_solicitado text,
    nombres_solicitados text,
    apellidos_solicitados text
);


--
-- Name: docente_colaborador_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.docente_colaborador_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: docente_colaborador_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.docente_colaborador_id_seq OWNED BY public.docente_colaborador.id;


--
-- Name: ejecuciones_respaldo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ejecuciones_respaldo (
    fecha_hora timestamp(3) with time zone NOT NULL,
    archivo text NOT NULL,
    estado text NOT NULL,
    tamano_bytes bigint,
    restaurado_en_prueba boolean NOT NULL,
    CONSTRAINT ejecuciones_respaldo_estado_check CHECK ((estado = ANY (ARRAY['EXITOSO'::text, 'FALLIDO'::text]))),
    CONSTRAINT ejecuciones_respaldo_tamano_bytes_check CHECK ((tamano_bytes >= 0))
);


--
-- Name: estudiantes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.estudiantes (
    id integer NOT NULL,
    ci text,
    nombre text NOT NULL,
    carga_id integer,
    apellido text,
    cod_sis text NOT NULL,
    usuario_id integer,
    foto_url text,
    perfil_completo boolean DEFAULT false NOT NULL,
    telefono text,
    qr_version integer DEFAULT 1 NOT NULL
);


--
-- Name: estudiantes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.estudiantes_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: estudiantes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.estudiantes_id_seq OWNED BY public.estudiantes.id;


--
-- Name: examen_carrera_materia; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.examen_carrera_materia (
    id_examen integer NOT NULL,
    id_carrera integer NOT NULL,
    id_materia integer NOT NULL
);


--
-- Name: examen_controlador; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.examen_controlador (
    id integer NOT NULL,
    id_examen integer NOT NULL,
    id_colaborador integer NOT NULL,
    asignado_por integer NOT NULL,
    fecha_asignacion timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    rol_asignacion text DEFAULT 'Control principal'::text NOT NULL,
    deleted_at timestamp(6) without time zone
);


--
-- Name: examen_controlador_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.examen_controlador_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: examen_controlador_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.examen_controlador_id_seq OWNED BY public.examen_controlador.id;


--
-- Name: examen_estudiante; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.examen_estudiante (
    id_estudiante integer NOT NULL,
    id_examen integer NOT NULL,
    estado_habilitado boolean DEFAULT true NOT NULL,
    motivo_inhabilitacion text
);


--
-- Name: examenes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.examenes (
    id integer NOT NULL,
    creado_en timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    "id_EstadoExam" integer NOT NULL,
    "id_reservaAmbiente" integer NOT NULL,
    id_usuario integer NOT NULL,
    normas_ex text,
    tipo_examen text NOT NULL,
    estado public."EstadoExamen" DEFAULT 'PROGRAMADO'::public."EstadoExamen" NOT NULL,
    fue_editado boolean DEFAULT false NOT NULL
);


--
-- Name: examenes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.examenes_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: examenes_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.examenes_id_seq OWNED BY public.examenes.id;


--
-- Name: expulsion; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.expulsion (
    id integer NOT NULL,
    examen_id integer NOT NULL,
    estudiante_id integer NOT NULL,
    docente_id integer NOT NULL,
    motivo character varying(50) NOT NULL,
    detalle character varying(500) DEFAULT ''::character varying NOT NULL,
    fecha_hora timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    caso public.caso_incidencia DEFAULT 'EXPULSION'::public.caso_incidencia NOT NULL
);


--
-- Name: expulsion_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.expulsion_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: expulsion_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.expulsion_id_seq OWNED BY public.expulsion.id;


--
-- Name: facultades; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.facultades (
    id integer NOT NULL,
    nombre text NOT NULL
);


--
-- Name: facultades_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.facultades_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: facultades_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.facultades_id_seq OWNED BY public.facultades.id;


--
-- Name: fotos_estudiante; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.fotos_estudiante (
    id integer NOT NULL,
    estudiante_id integer NOT NULL,
    archivo text NOT NULL,
    hash_sha256 text NOT NULL,
    estado text DEFAULT 'ACTIVA'::text NOT NULL,
    similitud double precision,
    creada_en timestamp(3) without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: fotos_estudiante_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.fotos_estudiante_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: fotos_estudiante_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.fotos_estudiante_id_seq OWNED BY public.fotos_estudiante.id;


--
-- Name: horario_fijo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.horario_fijo (
    id integer NOT NULL,
    periodo_nombre text NOT NULL,
    dia_semana text,
    hora_ini time without time zone NOT NULL,
    hora_fin time without time zone NOT NULL
);


--
-- Name: horario_fijo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.horario_fijo_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: horario_fijo_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.horario_fijo_id_seq OWNED BY public.horario_fijo.id;


--
-- Name: incidencia_ingreso; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.incidencia_ingreso (
    id integer NOT NULL,
    id_examen integer NOT NULL,
    registrado_por integer,
    id_estudiante integer,
    cod_sis_ingresado text,
    ci_ingresado text,
    nombre_referencial text,
    tipo_incidencia public."TipoIncidencia" NOT NULL,
    descripcion text,
    fecha_hora timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    cliente_sync_id text
);


--
-- Name: incidencia_ingreso_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.incidencia_ingreso_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: incidencia_ingreso_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.incidencia_ingreso_id_seq OWNED BY public.incidencia_ingreso.id;


--
-- Name: ingresos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ingresos (
    id integer NOT NULL,
    estudiante_id integer NOT NULL,
    examen_id integer NOT NULL,
    fecha_hora timestamp(3) without time zone NOT NULL,
    metodo text NOT NULL,
    registrado_por integer NOT NULL,
    cliente_sync_id text,
    es_offline boolean DEFAULT false NOT NULL,
    caso_excepcional character varying(50)
);


--
-- Name: ingresos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ingresos_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ingresos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ingresos_id_seq OWNED BY public.ingresos.id;


--
-- Name: materias; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.materias (
    id integer NOT NULL,
    sigla text,
    nombre text NOT NULL
);


--
-- Name: materias_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.materias_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: materias_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.materias_id_seq OWNED BY public.materias.id;


--
-- Name: modulos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.modulos (
    id integer NOT NULL,
    nombre text NOT NULL,
    activo boolean DEFAULT true NOT NULL
);


--
-- Name: modulos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.modulos_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: modulos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.modulos_id_seq OWNED BY public.modulos.id;


--
-- Name: permisos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permisos (
    id integer NOT NULL,
    modulo_id integer NOT NULL,
    clave text NOT NULL,
    descripcion text
);


--
-- Name: permisos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.permisos_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: permisos_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.permisos_id_seq OWNED BY public.permisos.id;


--
-- Name: programacion_respaldos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.programacion_respaldos (
    id integer NOT NULL,
    proximo_automatico timestamp(3) with time zone,
    latido timestamp(3) with time zone,
    ejecucion text,
    manual_pendiente boolean DEFAULT false NOT NULL,
    resultado_manual text,
    CONSTRAINT programacion_respaldos_ejecucion_check CHECK ((ejecucion = ANY (ARRAY['AUTOMATICA'::text, 'MANUAL'::text]))),
    CONSTRAINT programacion_respaldos_id_check CHECK ((id = 1)),
    CONSTRAINT programacion_respaldos_resultado_manual_check CHECK ((resultado_manual = ANY (ARRAY['EXITOSO'::text, 'FALLIDO'::text])))
);


--
-- Name: reserva_ambiente; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reserva_ambiente (
    id integer NOT NULL,
    fecha date NOT NULL,
    ambiente_id integer NOT NULL,
    docente_id integer NOT NULL,
    estado public."EstadoReserva" DEFAULT 'RESERVADO'::public."EstadoReserva" NOT NULL,
    horario_fijo_id integer NOT NULL
);


--
-- Name: reserva_ambiente_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.reserva_ambiente_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: reserva_ambiente_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.reserva_ambiente_id_seq OWNED BY public.reserva_ambiente.id;


--
-- Name: restauraciones_respaldo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.restauraciones_respaldo (
    id integer NOT NULL,
    fecha_respaldo timestamp(3) with time zone NOT NULL,
    archivo text NOT NULL,
    estado text NOT NULL,
    solicitado_por integer NOT NULL,
    solicitada_en timestamp(3) with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    base_restaurada text,
    error text,
    CONSTRAINT restauraciones_respaldo_estado_check CHECK ((estado = ANY (ARRAY['PENDIENTE'::text, 'EN_PROCESO'::text, 'COMPLETADA'::text, 'FALLIDA'::text])))
);


--
-- Name: restauraciones_respaldo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.restauraciones_respaldo_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: restauraciones_respaldo_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.restauraciones_respaldo_id_seq OWNED BY public.restauraciones_respaldo.id;


--
-- Name: rol_modulo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rol_modulo (
    rol_id integer NOT NULL,
    modulo_id integer NOT NULL
);


--
-- Name: rol_permiso; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rol_permiso (
    rol_id integer NOT NULL,
    permiso_id integer NOT NULL
);


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    id integer NOT NULL,
    nombre text NOT NULL,
    descripcion text,
    es_plantilla boolean DEFAULT false NOT NULL,
    deleted_at timestamp(3) without time zone
);


--
-- Name: roles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.roles_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: roles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.roles_id_seq OWNED BY public.roles.id;


--
-- Name: tipo_aula; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tipo_aula (
    id integer NOT NULL,
    nombre text NOT NULL
);


--
-- Name: tipo_aula_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.tipo_aula_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tipo_aula_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.tipo_aula_id_seq OWNED BY public.tipo_aula.id;


--
-- Name: token_recuperacion; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.token_recuperacion (
    id integer NOT NULL,
    token text NOT NULL,
    id_usuario integer NOT NULL,
    usado boolean DEFAULT false NOT NULL,
    expira_en timestamp without time zone NOT NULL,
    creado_en timestamp without time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: token_recuperacion_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.token_recuperacion_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: token_recuperacion_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.token_recuperacion_id_seq OWNED BY public.token_recuperacion.id;


--
-- Name: usuario_alcance; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.usuario_alcance (
    id integer NOT NULL,
    id_usuario integer NOT NULL,
    id_facultad integer,
    id_carrera integer,
    id_materia integer
);


--
-- Name: usuario_alcance_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.usuario_alcance_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: usuario_alcance_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.usuario_alcance_id_seq OWNED BY public.usuario_alcance.id;


--
-- Name: usuario_rol; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.usuario_rol (
    usuario_id integer NOT NULL,
    rol_id integer NOT NULL
);


--
-- Name: usuarios; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.usuarios (
    id integer NOT NULL,
    nombre text NOT NULL,
    email text,
    password_hash text NOT NULL,
    apellido text,
    deleted_at timestamp without time zone,
    telefono text,
    session_id text,
    debe_cambiar_password boolean DEFAULT false NOT NULL,
    debe_configurar_perfil boolean DEFAULT true NOT NULL
);


--
-- Name: usuarios_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.usuarios_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: usuarios_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.usuarios_id_seq OWNED BY public.usuarios.id;


--
-- Name: ambientes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ambientes ALTER COLUMN id SET DEFAULT nextval('public.ambientes_id_seq'::regclass);


--
-- Name: archivo_registros_hu21 id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.archivo_registros_hu21 ALTER COLUMN id SET DEFAULT nextval('public.archivo_registros_hu21_id_seq'::regclass);


--
-- Name: bitacora_auditoria id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bitacora_auditoria ALTER COLUMN id SET DEFAULT nextval('public.bitacora_auditoria_id_seq'::regclass);


--
-- Name: cargas_estudiantes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cargas_estudiantes ALTER COLUMN id SET DEFAULT nextval('public.cargas_estudiantes_id_seq'::regclass);


--
-- Name: carreras id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carreras ALTER COLUMN id SET DEFAULT nextval('public.carreras_id_seq'::regclass);


--
-- Name: codigos_qr id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.codigos_qr ALTER COLUMN id SET DEFAULT nextval('public.codigos_qr_id_seq'::regclass);


--
-- Name: docente_colaborador id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.docente_colaborador ALTER COLUMN id SET DEFAULT nextval('public.docente_colaborador_id_seq'::regclass);


--
-- Name: estudiantes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.estudiantes ALTER COLUMN id SET DEFAULT nextval('public.estudiantes_id_seq'::regclass);


--
-- Name: examen_controlador id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_controlador ALTER COLUMN id SET DEFAULT nextval('public.examen_controlador_id_seq'::regclass);


--
-- Name: examenes id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examenes ALTER COLUMN id SET DEFAULT nextval('public.examenes_id_seq'::regclass);


--
-- Name: expulsion id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.expulsion ALTER COLUMN id SET DEFAULT nextval('public.expulsion_id_seq'::regclass);


--
-- Name: facultades id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facultades ALTER COLUMN id SET DEFAULT nextval('public.facultades_id_seq'::regclass);


--
-- Name: fotos_estudiante id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fotos_estudiante ALTER COLUMN id SET DEFAULT nextval('public.fotos_estudiante_id_seq'::regclass);


--
-- Name: horario_fijo id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.horario_fijo ALTER COLUMN id SET DEFAULT nextval('public.horario_fijo_id_seq'::regclass);


--
-- Name: incidencia_ingreso id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.incidencia_ingreso ALTER COLUMN id SET DEFAULT nextval('public.incidencia_ingreso_id_seq'::regclass);


--
-- Name: ingresos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ingresos ALTER COLUMN id SET DEFAULT nextval('public.ingresos_id_seq'::regclass);


--
-- Name: materias id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.materias ALTER COLUMN id SET DEFAULT nextval('public.materias_id_seq'::regclass);


--
-- Name: modulos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modulos ALTER COLUMN id SET DEFAULT nextval('public.modulos_id_seq'::regclass);


--
-- Name: permisos id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permisos ALTER COLUMN id SET DEFAULT nextval('public.permisos_id_seq'::regclass);


--
-- Name: reserva_ambiente id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reserva_ambiente ALTER COLUMN id SET DEFAULT nextval('public.reserva_ambiente_id_seq'::regclass);


--
-- Name: restauraciones_respaldo id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restauraciones_respaldo ALTER COLUMN id SET DEFAULT nextval('public.restauraciones_respaldo_id_seq'::regclass);


--
-- Name: roles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles ALTER COLUMN id SET DEFAULT nextval('public.roles_id_seq'::regclass);


--
-- Name: tipo_aula id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tipo_aula ALTER COLUMN id SET DEFAULT nextval('public.tipo_aula_id_seq'::regclass);


--
-- Name: token_recuperacion id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.token_recuperacion ALTER COLUMN id SET DEFAULT nextval('public.token_recuperacion_id_seq'::regclass);


--
-- Name: usuario_alcance id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_alcance ALTER COLUMN id SET DEFAULT nextval('public.usuario_alcance_id_seq'::regclass);


--
-- Name: usuarios id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuarios ALTER COLUMN id SET DEFAULT nextval('public.usuarios_id_seq'::regclass);


--
-- Data for Name: _prisma_migrations; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public._prisma_migrations VALUES ('47713edb-9473-41e4-91fc-6dbda1f9f4cb', 'a25f6e3aae4b4d07376630f036330cc792c270ee7ffd1eb937f0c3a779263592', '2026-12-07 17:29:22.918676-04', '20260913002115_init', NULL, NULL, '2026-12-07 17:29:22.766888-04', 1);
INSERT INTO public._prisma_migrations VALUES ('d6a5f4b0-d67b-41f9-a504-895b0fb2d627', '47b52f772804fe20e87357a26cd0d467b9031e93911bb81d355320448b226bfe', '2026-12-07 17:29:23.407352-04', '20261102155730_add_expulsion', NULL, NULL, '2026-12-07 17:29:23.382111-04', 1);
INSERT INTO public._prisma_migrations VALUES ('dc9f93bf-9d88-4b67-8ebe-9e10b1db5b05', '3689e0db2134f3e57265e503b769fc577b5628fe551047e4ad3448a6091eb95b', '2026-12-07 17:29:23.180417-04', '20260918185921_actualizacion_notion', NULL, NULL, '2026-12-07 17:29:22.920068-04', 1);
INSERT INTO public._prisma_migrations VALUES ('e3d595a2-be71-4adb-8f78-61db036d25bb', '9e5a99c4499edbc347b9ee5bec161f4dadf72c51c7377702b44954443925ea2d', '2026-12-07 17:29:23.183727-04', '20260919024435_sync_roles_soft_delete', NULL, NULL, '2026-12-07 17:29:23.181093-04', 1);
INSERT INTO public._prisma_migrations VALUES ('9033634d-d8d0-4822-98b8-3acc7380a0b9', '219997f570cc2e5f0b9b41ea26c7f7cdabf513a1012c881b41f895f51b6d0e99', '2026-12-07 17:29:23.204538-04', '20260919183051_migrar_a_enums', NULL, NULL, '2026-12-07 17:29:23.184386-04', 1);
INSERT INTO public._prisma_migrations VALUES ('b5ab7d7b-aeee-48ad-9456-756db8814163', '3b29a94f47eff8f6c82e26e5c1af269338ffa1759f3cd00415350ad16cc7a77e', '2026-12-07 17:29:23.419947-04', '20261103000000_sprint3_hu17_hu18_hu20', NULL, NULL, '2026-12-07 17:29:23.409249-04', 1);
INSERT INTO public._prisma_migrations VALUES ('eb0347a1-79c2-4638-855b-84c970a3f821', '7afe71ecaa02c48223f9ab0fb5463c971a6b0abab4a162a35fbe903c4f653980', '2026-12-07 17:29:23.210375-04', '20260920151046_agregar', NULL, NULL, '2026-12-07 17:29:23.205723-04', 1);
INSERT INTO public._prisma_migrations VALUES ('0b54a62f-6571-4c65-b286-8f3a67d6fe90', '83e78cde1f7a5147994ea50312bedcdae34abc1f8f5e94974c17805aa88e597d', '2026-12-07 17:29:23.213298-04', '20260920174956_single_session', NULL, NULL, '2026-12-07 17:29:23.210987-04', 1);
INSERT INTO public._prisma_migrations VALUES ('699b8ab0-001f-479e-91ca-d3550266fc79', '77df283c9e360e6ef656af0092ff80fbd0f7767380b5689d2683fab8643a5403', '2026-12-07 17:29:23.23428-04', '20261002040724', NULL, NULL, '2026-12-07 17:29:23.213893-04', 1);
INSERT INTO public._prisma_migrations VALUES ('ae2a9aa2-6883-4e71-bf60-81eb92e20ee2', '03536452ca0b4ae0a7aa0bd1fecef95a160fcd02162340796b352b1d85c67594', '2026-12-07 17:29:23.476891-04', '20261103210000_hu21_auditoria', NULL, NULL, '2026-12-07 17:29:23.420871-04', 1);
INSERT INTO public._prisma_migrations VALUES ('08186ab2-6fc4-4c77-80a6-5b0045374aa6', 'b089273ff9e812aed170ebefda32c19edf2d0ad255614fef7cf58dcd151f11cd', '2026-12-07 17:29:23.31428-04', '20261010213032_sprint2_schema', NULL, NULL, '2026-12-07 17:29:23.235533-04', 1);
INSERT INTO public._prisma_migrations VALUES ('95db3e7f-7f2a-4ddd-939d-6d9b78540f6d', 'c9e08264ff2a8bd97ce28152bc2444d911e731d7eb366ab52e1d65ee56d9d3a8', '2026-12-07 17:29:23.318479-04', '20261017213500_colaborador_campos_solicitud', NULL, NULL, '2026-12-07 17:29:23.315204-04', 1);
INSERT INTO public._prisma_migrations VALUES ('de99ac47-f044-4ff0-8f35-a0861b96f30f', '9c92533ed89a71da9a8c911adf5340bfcd2bf66555bad3a1fc4a3a2c749676b3', '2026-12-07 17:29:23.348216-04', '20261020001257_agregar_columna_existe', NULL, NULL, '2026-12-07 17:29:23.319386-04', 1);
INSERT INTO public._prisma_migrations VALUES ('e1762fbf-55ee-49b9-9a1b-e10972ce7eff', 'ec63ad16759e2d6bdee1c05857ed9c52be7c9b20927e1f99dcb6a252fae2907d', '2026-12-07 17:29:23.510201-04', '20261110120500_alinear_expulsiones', NULL, NULL, '2026-12-07 17:29:23.477813-04', 1);
INSERT INTO public._prisma_migrations VALUES ('7a439d02-cd17-476c-8464-e9e1823060c6', '24ffef48954516969c037f1a95843374f637a31794e24e39b38616402af6c268', '2026-12-07 17:29:23.351442-04', '20261021120000_hu6_usuario_estudiante_perfil', NULL, NULL, '2026-12-07 17:29:23.349231-04', 1);
INSERT INTO public._prisma_migrations VALUES ('3e79d2c3-7f1d-4782-8633-94f87ac7203c', '6599f99cdf98b964a8392f0db14fe3b63c7713e29ca7d168a09dd74bd455e726', '2026-12-07 17:29:23.373373-04', '20261022030000_hu6_qr_examen_campos', NULL, NULL, '2026-12-07 17:29:23.352143-04', 1);
INSERT INTO public._prisma_migrations VALUES ('8e24893f-232d-4c68-a344-658ed1c61f75', '489f6f8d87995dcab9bfa62160ecc36ae438e767e0f81b1c211b9047c87f38f7', '2026-12-07 17:29:23.381181-04', '20261023150000_incidencia_cliente_sync_id', NULL, NULL, '2026-12-07 17:29:23.37527-04', 1);
INSERT INTO public._prisma_migrations VALUES ('cdc0b654-f103-45c4-8727-c2da656de4e1', 'e2b91632372b85b91c831f297119ef2131fc731d003b9a9579ff2b5047e4e040', '2026-12-07 17:29:23.517706-04', '20261112130500_hu21_compatibilidad', NULL, NULL, '2026-12-07 17:29:23.510761-04', 1);
INSERT INTO public._prisma_migrations VALUES ('901749c0-0324-4e5d-9771-fc432c810332', 'ef11cfc33e686a899f24688edee7f1477a48e4f4e26a0bed3e2f83f06fa2a6b3', '2026-12-07 17:29:23.524671-04', '20261115180000_hu13_autoaprobacion', NULL, NULL, '2026-12-07 17:29:23.518422-04', 1);
INSERT INTO public._prisma_migrations VALUES ('6e54252b-bd4b-4dc6-b657-8e1a08b5ca16', '81296534671b6162be63caed0cb9cb0052249e83714e2bbbaec6bb00e4be9ad8', '2026-12-07 17:29:23.554517-04', '20261117140000_hu21_respaldos', NULL, NULL, '2026-12-07 17:29:23.525857-04', 1);


--
-- Data for Name: ambientes; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.ambientes VALUES (1, 'Laboratorio Informática 1 (FCyT)', 40, 1, 2, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (2, 'Laboratorio Informática 2 (FCyT)', 40, 1, 2, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (3, 'Aula A-101 (FCyT)', 60, 1, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (4, 'Aula A-102 (FCyT)', 60, 1, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (5, 'Aula B-201 (FCyT)', 80, 1, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (6, 'Aula B-202 (FCyT)', 80, 1, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (7, 'Auditorio FCyT', 200, 1, 3, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (8, 'Aula 101 (FCE)', 70, 2, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (9, 'Aula 102 (FCE)', 70, 2, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (10, 'Sala de Cómputo FCE', 35, 2, 2, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (11, 'Auditorio FCE', 180, 2, 3, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (12, 'Aula 201 (FHCE)', 50, 3, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (13, 'Aula 202 (FHCE)', 50, 3, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (14, 'Laboratorio de Psicología (FHCE)', 25, 3, 2, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (15, 'Aula 301 (FCJP)', 90, 4, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (16, 'Aula 302 (FCJP)', 90, 4, 1, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (17, 'Sala de Simulación Jurídica (FCJP)', 40, 4, 2, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (18, 'Aula Magna FM', 300, 5, 3, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (19, 'Laboratorio Anatomía FM', 30, 5, 2, 'DISPONIBLE');
INSERT INTO public.ambientes VALUES (20, 'Aula A FM', 100, 5, 1, 'DISPONIBLE');


--
-- Data for Name: archivo_registros_hu21; Type: TABLE DATA; Schema: public; Owner: -
--



--
-- Data for Name: bitacora_auditoria; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.bitacora_auditoria VALUES (1, NULL, 'CREACION', 'CRUD', 'modulos', 1, NULL, '{"id": 1, "activo": true, "nombre": "Usuarios", "_registro": "Usuarios", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (2, NULL, 'CREACION', 'CRUD', 'modulos', 2, NULL, '{"id": 2, "activo": true, "nombre": "Roles", "_registro": "Roles", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (3, NULL, 'CREACION', 'CRUD', 'modulos', 3, NULL, '{"id": 3, "activo": true, "nombre": "Examenes", "_registro": "Examenes", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (4, NULL, 'CREACION', 'CRUD', 'modulos', 4, NULL, '{"id": 4, "activo": true, "nombre": "Estudiantes", "_registro": "Estudiantes", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (5, NULL, 'CREACION', 'CRUD', 'modulos', 5, NULL, '{"id": 5, "activo": true, "nombre": "Auditoria", "_registro": "Auditoria", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (6, NULL, 'CREACION', 'CRUD', 'modulos', 6, NULL, '{"id": 6, "activo": true, "nombre": "Ambientes", "_registro": "Ambientes", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (7, NULL, 'CREACION', 'CRUD', 'modulos', 7, NULL, '{"id": 7, "activo": true, "nombre": "Portal Estudiante", "_registro": "Portal Estudiante", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (8, NULL, 'CREACION', 'CRUD', 'modulos', 8, NULL, '{"id": 8, "activo": true, "nombre": "Control de ingreso", "_registro": "Control de ingreso", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (9, NULL, 'CREACION', 'CRUD', 'modulos', 9, NULL, '{"id": 9, "activo": true, "nombre": "Registro de ingresos", "_registro": "Registro de ingresos", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (10, NULL, 'CREACION', 'CRUD', 'modulos', 10, NULL, '{"id": 10, "activo": true, "nombre": "Incidencias", "_registro": "Incidencias", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (11, NULL, 'CREACION', 'CRUD', 'modulos', 11, NULL, '{"id": 11, "activo": true, "nombre": "Colaboradores", "_registro": "Colaboradores", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (12, NULL, 'CREACION', 'CRUD', 'modulos', 12, NULL, '{"id": 12, "activo": true, "nombre": "Expulsiones", "_registro": "Expulsiones", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (13, NULL, 'CREACION', 'CRUD', 'modulos', 13, NULL, '{"id": 13, "activo": true, "nombre": "Ingresos", "_registro": "Ingresos", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (14, NULL, 'CREACION', 'CRUD', 'modulos', 14, NULL, '{"id": 14, "activo": true, "nombre": "Observaciones", "_registro": "Observaciones", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (15, NULL, 'CREACION', 'CRUD', 'modulos', 15, NULL, '{"id": 15, "activo": true, "nombre": "Casos Excepcionales", "_registro": "Casos Excepcionales", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (16, NULL, 'CREACION', 'CRUD', 'permisos', 1, NULL, '{"id": 1, "clave": "usuarios.ver", "_registro": "Módulo #1", "modulo_id": 1, "descripcion": "Ver listado de usuarios", "_referencias": {"modulo_id": "Usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (17, NULL, 'CREACION', 'CRUD', 'permisos', 2, NULL, '{"id": 2, "clave": "usuarios.crear", "_registro": "Módulo #1", "modulo_id": 1, "descripcion": "Crear nuevos usuarios", "_referencias": {"modulo_id": "Usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (18, NULL, 'CREACION', 'CRUD', 'permisos', 3, NULL, '{"id": 3, "clave": "usuarios.editar", "_registro": "Módulo #1", "modulo_id": 1, "descripcion": "Editar usuarios existentes", "_referencias": {"modulo_id": "Usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (19, NULL, 'CREACION', 'CRUD', 'permisos', 4, NULL, '{"id": 4, "clave": "usuarios.desactivar", "_registro": "Módulo #1", "modulo_id": 1, "descripcion": "Desactivar/dar de baja usuarios", "_referencias": {"modulo_id": "Usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (20, NULL, 'CREACION', 'CRUD', 'permisos', 5, NULL, '{"id": 5, "clave": "roles.ver", "_registro": "Módulo #2", "modulo_id": 2, "descripcion": "Ver listado de roles", "_referencias": {"modulo_id": "Roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (21, NULL, 'CREACION', 'CRUD', 'permisos', 6, NULL, '{"id": 6, "clave": "roles.crear", "_registro": "Módulo #2", "modulo_id": 2, "descripcion": "Crear nuevos roles", "_referencias": {"modulo_id": "Roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (22, NULL, 'CREACION', 'CRUD', 'permisos', 7, NULL, '{"id": 7, "clave": "roles.editar", "_registro": "Módulo #2", "modulo_id": 2, "descripcion": "Editar roles existentes", "_referencias": {"modulo_id": "Roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (23, NULL, 'CREACION', 'CRUD', 'permisos', 8, NULL, '{"id": 8, "clave": "roles.eliminar", "_registro": "Módulo #2", "modulo_id": 2, "descripcion": "Eliminar roles dinamicos", "_referencias": {"modulo_id": "Roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (24, NULL, 'CREACION', 'CRUD', 'permisos', 9, NULL, '{"id": 9, "clave": "examenes.ver", "_registro": "Módulo #3", "modulo_id": 3, "descripcion": "Ver listado de examenes", "_referencias": {"modulo_id": "Examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (25, NULL, 'CREACION', 'CRUD', 'permisos', 10, NULL, '{"id": 10, "clave": "examenes.crear", "_registro": "Módulo #3", "modulo_id": 3, "descripcion": "Crear nuevos examenes", "_referencias": {"modulo_id": "Examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (26, NULL, 'CREACION', 'CRUD', 'permisos', 11, NULL, '{"id": 11, "clave": "examenes.editar", "_registro": "Módulo #3", "modulo_id": 3, "descripcion": "Editar examenes", "_referencias": {"modulo_id": "Examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (27, NULL, 'CREACION', 'CRUD', 'permisos', 12, NULL, '{"id": 12, "clave": "examenes.eliminar", "_registro": "Módulo #3", "modulo_id": 3, "descripcion": "Eliminar examenes", "_referencias": {"modulo_id": "Examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (28, NULL, 'CREACION', 'CRUD', 'permisos', 13, NULL, '{"id": 13, "clave": "estudiantes.ver", "_registro": "Módulo #4", "modulo_id": 4, "descripcion": "Ver listado de estudiantes", "_referencias": {"modulo_id": "Estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (29, NULL, 'CREACION', 'CRUD', 'permisos', 14, NULL, '{"id": 14, "clave": "estudiantes.cargar", "_registro": "Módulo #4", "modulo_id": 4, "descripcion": "Cargar padron de estudiantes", "_referencias": {"modulo_id": "Estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (30, NULL, 'CREACION', 'CRUD', 'permisos', 15, NULL, '{"id": 15, "clave": "estudiantes.habilitar", "_registro": "Módulo #4", "modulo_id": 4, "descripcion": "Habilitar/inhabilitar estudiantes", "_referencias": {"modulo_id": "Estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (31, NULL, 'CREACION', 'CRUD', 'permisos', 16, NULL, '{"id": 16, "clave": "auditoria.ver", "_registro": "Módulo #5", "modulo_id": 5, "descripcion": "Ver bitacora de auditoria", "_referencias": {"modulo_id": "Auditoria"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (32, NULL, 'CREACION', 'CRUD', 'permisos', 17, NULL, '{"id": 17, "clave": "ambientes.ver", "_registro": "Módulo #6", "modulo_id": 6, "descripcion": "Ver listado de ambientes", "_referencias": {"modulo_id": "Ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (33, NULL, 'CREACION', 'CRUD', 'permisos', 18, NULL, '{"id": 18, "clave": "ambientes.editar", "_registro": "Módulo #6", "modulo_id": 6, "descripcion": "Editar ambientes (Admin)", "_referencias": {"modulo_id": "Ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (34, NULL, 'CREACION', 'CRUD', 'permisos', 19, NULL, '{"id": 19, "clave": "ambientes.registrar_reserva", "_registro": "Módulo #6", "modulo_id": 6, "descripcion": "Registrar reserva de ambiente (Docente)", "_referencias": {"modulo_id": "Ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (35, NULL, 'CREACION', 'CRUD', 'permisos', 20, NULL, '{"id": 20, "clave": "ambientes.cancelar_reserva", "_registro": "Módulo #6", "modulo_id": 6, "descripcion": "Cancelar reserva de ambiente (Docente)", "_referencias": {"modulo_id": "Ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (36, NULL, 'CREACION', 'CRUD', 'permisos', 21, NULL, '{"id": 21, "clave": "portal_estudiante.ver_examenes", "_registro": "Módulo #7", "modulo_id": 7, "descripcion": "Ver examenes habilitados (Estudiante)", "_referencias": {"modulo_id": "Portal Estudiante"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (37, NULL, 'CREACION', 'CRUD', 'permisos', 22, NULL, '{"id": 22, "clave": "portal_estudiante.generar_qr", "_registro": "Módulo #7", "modulo_id": 7, "descripcion": "Generar codigo QR de ingreso (Estudiante)", "_referencias": {"modulo_id": "Portal Estudiante"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (38, NULL, 'CREACION', 'CRUD', 'permisos', 23, NULL, '{"id": 23, "clave": "control_ingreso.ver_examenes_asignados", "_registro": "Módulo #8", "modulo_id": 8, "descripcion": "Ver examenes asignados (Control)", "_referencias": {"modulo_id": "Control de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (39, NULL, 'CREACION', 'CRUD', 'permisos', 24, NULL, '{"id": 24, "clave": "control_ingreso.escanear_qr", "_registro": "Módulo #8", "modulo_id": 8, "descripcion": "Escanear QR de estudiantes (Control)", "_referencias": {"modulo_id": "Control de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (40, NULL, 'CREACION', 'CRUD', 'permisos', 25, NULL, '{"id": 25, "clave": "control_ingreso.registro_manual", "_registro": "Módulo #8", "modulo_id": 8, "descripcion": "Registro manual de ingreso (Control)", "_referencias": {"modulo_id": "Control de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (41, NULL, 'CREACION', 'CRUD', 'permisos', 26, NULL, '{"id": 26, "clave": "registro_ingresos.ver", "_registro": "Módulo #9", "modulo_id": 9, "descripcion": "Ver lista de ingresos del examen", "_referencias": {"modulo_id": "Registro de ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (42, NULL, 'CREACION', 'CRUD', 'permisos', 27, NULL, '{"id": 27, "clave": "incidencias.ver", "_registro": "Módulo #10", "modulo_id": 10, "descripcion": "Ver incidencias del examen", "_referencias": {"modulo_id": "Incidencias"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (43, NULL, 'CREACION', 'CRUD', 'permisos', 28, NULL, '{"id": 28, "clave": "incidencias.registrar", "_registro": "Módulo #10", "modulo_id": 10, "descripcion": "Registrar incidencias de ingreso", "_referencias": {"modulo_id": "Incidencias"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (44, NULL, 'CREACION', 'CRUD', 'permisos', 29, NULL, '{"id": 29, "clave": "colaboradores.ver", "_registro": "Módulo #11", "modulo_id": 11, "descripcion": "Ver nomina de colaboradores (Docente)", "_referencias": {"modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 29}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (45, NULL, 'CREACION', 'CRUD', 'permisos', 30, NULL, '{"id": 30, "clave": "colaboradores.solicitar", "_registro": "Módulo #11", "modulo_id": 11, "descripcion": "Solicitar colaborador (Docente)", "_referencias": {"modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 30}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (46, NULL, 'CREACION', 'CRUD', 'permisos', 31, NULL, '{"id": 31, "clave": "colaboradores.asignar_examen", "_registro": "Módulo #11", "modulo_id": 11, "descripcion": "Asignar colaborador a examen (Docente)", "_referencias": {"modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 31}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (47, NULL, 'CREACION', 'CRUD', 'permisos', 32, NULL, '{"id": 32, "clave": "colaboradores.desasignar_examen", "_registro": "Módulo #11", "modulo_id": 11, "descripcion": "Desasignar colaborador de examen (Docente)", "_referencias": {"modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 32}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (48, NULL, 'CREACION', 'CRUD', 'permisos', 33, NULL, '{"id": 33, "clave": "colaboradores.dar_de_baja", "_registro": "Módulo #11", "modulo_id": 11, "descripcion": "Dar de baja colaborador de la nomina (Docente)", "_referencias": {"modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 33}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (49, NULL, 'CREACION', 'CRUD', 'permisos', 34, NULL, '{"id": 34, "clave": "colaboradores.ver_solicitudes", "_registro": "Módulo #11", "modulo_id": 11, "descripcion": "Ver solicitudes de colaboracion (Administrador)", "_referencias": {"modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 34}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (50, NULL, 'CREACION', 'CRUD', 'permisos', 35, NULL, '{"id": 35, "clave": "colaboradores.aprobar", "_registro": "Módulo #11", "modulo_id": 11, "descripcion": "Aprobar/rechazar solicitudes (Administrador)", "_referencias": {"modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 35}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (51, NULL, 'CREACION', 'CRUD', 'permisos', 36, NULL, '{"id": 36, "clave": "expulsiones.ver", "_registro": "Módulo #12", "modulo_id": 12, "descripcion": "Ver expulsiones de estudiantes", "_referencias": {"modulo_id": "Expulsiones"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 36}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (52, NULL, 'CREACION', 'CRUD', 'permisos', 37, NULL, '{"id": 37, "clave": "expulsiones.registrar", "_registro": "Módulo #12", "modulo_id": 12, "descripcion": "Registrar expulsion de estudiante", "_referencias": {"modulo_id": "Expulsiones"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (53, NULL, 'CREACION', 'CRUD', 'permisos', 38, NULL, '{"id": 38, "clave": "ingresos.descargar_reporte", "_registro": "Módulo #13", "modulo_id": 13, "descripcion": "Descargar reporte de ingresos del examen (HU17)", "_referencias": {"modulo_id": "Ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (54, NULL, 'CREACION', 'CRUD', 'permisos', 39, NULL, '{"id": 39, "clave": "observaciones.descargar_reporte", "_registro": "Módulo #14", "modulo_id": 14, "descripcion": "Descargar reporte de observaciones del examen (HU18)", "_referencias": {"modulo_id": "Observaciones"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (55, NULL, 'CREACION', 'CRUD', 'permisos', 40, NULL, '{"id": 40, "clave": "casos_excepcionales.registrar", "_registro": "Módulo #15", "modulo_id": 15, "descripcion": "Registrar ingreso por caso excepcional (HU20)", "_referencias": {"modulo_id": "Casos Excepcionales"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 40}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (56, NULL, 'CREACION', 'CRUD', 'roles', 1, NULL, '{"id": 1, "nombre": "Administrador Total", "_registro": "Administrador Total", "deleted_at": null, "descripcion": "Control total del sistema ExaControl UMSS", "_referencias": {}, "es_plantilla": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (57, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver listado de usuarios · Administrador Total", "permiso_id": 1, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver listado de usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (58, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Crear nuevos usuarios · Administrador Total", "permiso_id": 2, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Crear nuevos usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (59, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Editar usuarios existentes · Administrador Total", "permiso_id": 3, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Editar usuarios existentes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (60, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Desactivar/dar de baja usuarios · Administrador Total", "permiso_id": 4, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Desactivar/dar de baja usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (61, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver listado de roles · Administrador Total", "permiso_id": 5, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver listado de roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (62, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Crear nuevos roles · Administrador Total", "permiso_id": 6, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Crear nuevos roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (63, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Editar roles existentes · Administrador Total", "permiso_id": 7, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Editar roles existentes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (64, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Eliminar roles dinamicos · Administrador Total", "permiso_id": 8, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Eliminar roles dinamicos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (65, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver listado de examenes · Administrador Total", "permiso_id": 9, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver listado de examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (66, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Crear nuevos examenes · Administrador Total", "permiso_id": 10, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Crear nuevos examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (67, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Editar examenes · Administrador Total", "permiso_id": 11, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Editar examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (68, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Eliminar examenes · Administrador Total", "permiso_id": 12, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Eliminar examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (69, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver listado de estudiantes · Administrador Total", "permiso_id": 13, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver listado de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (70, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Cargar padron de estudiantes · Administrador Total", "permiso_id": 14, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Cargar padron de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (71, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Habilitar/inhabilitar estudiantes · Administrador Total", "permiso_id": 15, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Habilitar/inhabilitar estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (72, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver bitacora de auditoria · Administrador Total", "permiso_id": 16, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver bitacora de auditoria"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (73, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver listado de ambientes · Administrador Total", "permiso_id": 17, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver listado de ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (74, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Editar ambientes (Admin) · Administrador Total", "permiso_id": 18, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Editar ambientes (Admin)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (75, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Registrar reserva de ambiente (Docente) · Administrador Total", "permiso_id": 19, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Registrar reserva de ambiente (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (76, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Cancelar reserva de ambiente (Docente) · Administrador Total", "permiso_id": 20, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Cancelar reserva de ambiente (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (77, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver examenes habilitados (Estudiante) · Administrador Total", "permiso_id": 21, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver examenes habilitados (Estudiante)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (78, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Generar codigo QR de ingreso (Estudiante) · Administrador Total", "permiso_id": 22, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Generar codigo QR de ingreso (Estudiante)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (79, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver examenes asignados (Control) · Administrador Total", "permiso_id": 23, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver examenes asignados (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (80, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Escanear QR de estudiantes (Control) · Administrador Total", "permiso_id": 24, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Escanear QR de estudiantes (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (81, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Registro manual de ingreso (Control) · Administrador Total", "permiso_id": 25, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Registro manual de ingreso (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (82, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver lista de ingresos del examen · Administrador Total", "permiso_id": 26, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver lista de ingresos del examen"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (83, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver incidencias del examen · Administrador Total", "permiso_id": 27, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver incidencias del examen"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (84, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Registrar incidencias de ingreso · Administrador Total", "permiso_id": 28, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Registrar incidencias de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (85, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver nomina de colaboradores (Docente) · Administrador Total", "permiso_id": 29, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver nomina de colaboradores (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 29}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (86, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Solicitar colaborador (Docente) · Administrador Total", "permiso_id": 30, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Solicitar colaborador (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 30}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (87, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Asignar colaborador a examen (Docente) · Administrador Total", "permiso_id": 31, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Asignar colaborador a examen (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 31}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (88, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Desasignar colaborador de examen (Docente) · Administrador Total", "permiso_id": 32, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Desasignar colaborador de examen (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 32}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (89, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Dar de baja colaborador de la nomina (Docente) · Administrador Total", "permiso_id": 33, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Dar de baja colaborador de la nomina (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 33}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (90, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver solicitudes de colaboracion (Administrador) · Administrador Total", "permiso_id": 34, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver solicitudes de colaboracion (Administrador)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 34}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (91, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Aprobar/rechazar solicitudes (Administrador) · Administrador Total", "permiso_id": 35, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Aprobar/rechazar solicitudes (Administrador)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 35}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (92, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Ver expulsiones de estudiantes · Administrador Total", "permiso_id": 36, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Ver expulsiones de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 36}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (93, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Registrar expulsion de estudiante · Administrador Total", "permiso_id": 37, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Registrar expulsion de estudiante"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (94, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Descargar reporte de ingresos del examen (HU17) · Administrador Total", "permiso_id": 38, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Descargar reporte de ingresos del examen (HU17)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (141, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Expulsiones · Docente", "modulo_id": 12, "_referencias": {"rol_id": "Docente", "modulo_id": "Expulsiones"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (95, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Descargar reporte de observaciones del examen (HU18) · Administrador Total", "permiso_id": 39, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Descargar reporte de observaciones del examen (HU18)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (96, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 1, "_registro": "Registrar ingreso por caso excepcional (HU20) · Administrador Total", "permiso_id": 40, "_referencias": {"rol_id": "Administrador Total", "permiso_id": "Registrar ingreso por caso excepcional (HU20)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "permiso_id": 40}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (97, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Usuarios · Administrador Total", "modulo_id": 1, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (98, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Roles · Administrador Total", "modulo_id": 2, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (99, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Examenes · Administrador Total", "modulo_id": 3, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (100, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Estudiantes · Administrador Total", "modulo_id": 4, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (101, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Auditoria · Administrador Total", "modulo_id": 5, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Auditoria"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (102, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Ambientes · Administrador Total", "modulo_id": 6, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (103, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Portal Estudiante · Administrador Total", "modulo_id": 7, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Portal Estudiante"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (104, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Control de ingreso · Administrador Total", "modulo_id": 8, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Control de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (105, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Registro de ingresos · Administrador Total", "modulo_id": 9, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Registro de ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (106, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Incidencias · Administrador Total", "modulo_id": 10, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Incidencias"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (107, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Colaboradores · Administrador Total", "modulo_id": 11, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (108, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Expulsiones · Administrador Total", "modulo_id": 12, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Expulsiones"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (109, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Ingresos · Administrador Total", "modulo_id": 13, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (110, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Observaciones · Administrador Total", "modulo_id": 14, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Observaciones"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (111, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 1, "_registro": "Casos Excepcionales · Administrador Total", "modulo_id": 15, "_referencias": {"rol_id": "Administrador Total", "modulo_id": "Casos Excepcionales"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "modulo_id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (112, NULL, 'CREACION', 'CRUD', 'roles', 2, NULL, '{"id": 2, "nombre": "Docente", "_registro": "Docente", "deleted_at": null, "descripcion": "Docente universitario con acceso a sus propios exámenes", "_referencias": {}, "es_plantilla": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (113, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Ver listado de examenes · Docente", "permiso_id": 9, "_referencias": {"rol_id": "Docente", "permiso_id": "Ver listado de examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (114, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Crear nuevos examenes · Docente", "permiso_id": 10, "_referencias": {"rol_id": "Docente", "permiso_id": "Crear nuevos examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (115, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Editar examenes · Docente", "permiso_id": 11, "_referencias": {"rol_id": "Docente", "permiso_id": "Editar examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (116, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Eliminar examenes · Docente", "permiso_id": 12, "_referencias": {"rol_id": "Docente", "permiso_id": "Eliminar examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (117, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Ver listado de estudiantes · Docente", "permiso_id": 13, "_referencias": {"rol_id": "Docente", "permiso_id": "Ver listado de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (118, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Cargar padron de estudiantes · Docente", "permiso_id": 14, "_referencias": {"rol_id": "Docente", "permiso_id": "Cargar padron de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (119, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Habilitar/inhabilitar estudiantes · Docente", "permiso_id": 15, "_referencias": {"rol_id": "Docente", "permiso_id": "Habilitar/inhabilitar estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (120, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Ver listado de ambientes · Docente", "permiso_id": 17, "_referencias": {"rol_id": "Docente", "permiso_id": "Ver listado de ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (121, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Registrar reserva de ambiente (Docente) · Docente", "permiso_id": 19, "_referencias": {"rol_id": "Docente", "permiso_id": "Registrar reserva de ambiente (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (122, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Cancelar reserva de ambiente (Docente) · Docente", "permiso_id": 20, "_referencias": {"rol_id": "Docente", "permiso_id": "Cancelar reserva de ambiente (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (123, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Ver nomina de colaboradores (Docente) · Docente", "permiso_id": 29, "_referencias": {"rol_id": "Docente", "permiso_id": "Ver nomina de colaboradores (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 29}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (124, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Solicitar colaborador (Docente) · Docente", "permiso_id": 30, "_referencias": {"rol_id": "Docente", "permiso_id": "Solicitar colaborador (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 30}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (125, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Asignar colaborador a examen (Docente) · Docente", "permiso_id": 31, "_referencias": {"rol_id": "Docente", "permiso_id": "Asignar colaborador a examen (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 31}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (126, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Desasignar colaborador de examen (Docente) · Docente", "permiso_id": 32, "_referencias": {"rol_id": "Docente", "permiso_id": "Desasignar colaborador de examen (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 32}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (127, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Dar de baja colaborador de la nomina (Docente) · Docente", "permiso_id": 33, "_referencias": {"rol_id": "Docente", "permiso_id": "Dar de baja colaborador de la nomina (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 33}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (128, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Ver lista de ingresos del examen · Docente", "permiso_id": 26, "_referencias": {"rol_id": "Docente", "permiso_id": "Ver lista de ingresos del examen"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (129, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Ver incidencias del examen · Docente", "permiso_id": 27, "_referencias": {"rol_id": "Docente", "permiso_id": "Ver incidencias del examen"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (130, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Ver expulsiones de estudiantes · Docente", "permiso_id": 36, "_referencias": {"rol_id": "Docente", "permiso_id": "Ver expulsiones de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 36}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (131, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Registrar expulsion de estudiante · Docente", "permiso_id": 37, "_referencias": {"rol_id": "Docente", "permiso_id": "Registrar expulsion de estudiante"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (132, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Descargar reporte de ingresos del examen (HU17) · Docente", "permiso_id": 38, "_referencias": {"rol_id": "Docente", "permiso_id": "Descargar reporte de ingresos del examen (HU17)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (133, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Descargar reporte de observaciones del examen (HU18) · Docente", "permiso_id": 39, "_referencias": {"rol_id": "Docente", "permiso_id": "Descargar reporte de observaciones del examen (HU18)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (134, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 2, "_registro": "Registrar ingreso por caso excepcional (HU20) · Docente", "permiso_id": 40, "_referencias": {"rol_id": "Docente", "permiso_id": "Registrar ingreso por caso excepcional (HU20)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "permiso_id": 40}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (135, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Examenes · Docente", "modulo_id": 3, "_referencias": {"rol_id": "Docente", "modulo_id": "Examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (136, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Estudiantes · Docente", "modulo_id": 4, "_referencias": {"rol_id": "Docente", "modulo_id": "Estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (137, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Ambientes · Docente", "modulo_id": 6, "_referencias": {"rol_id": "Docente", "modulo_id": "Ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (138, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Colaboradores · Docente", "modulo_id": 11, "_referencias": {"rol_id": "Docente", "modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (139, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Registro de ingresos · Docente", "modulo_id": 9, "_referencias": {"rol_id": "Docente", "modulo_id": "Registro de ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (140, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Incidencias · Docente", "modulo_id": 10, "_referencias": {"rol_id": "Docente", "modulo_id": "Incidencias"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (142, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Ingresos · Docente", "modulo_id": 13, "_referencias": {"rol_id": "Docente", "modulo_id": "Ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (143, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Observaciones · Docente", "modulo_id": 14, "_referencias": {"rol_id": "Docente", "modulo_id": "Observaciones"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (144, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 2, "_registro": "Casos Excepcionales · Docente", "modulo_id": 15, "_referencias": {"rol_id": "Docente", "modulo_id": "Casos Excepcionales"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "modulo_id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (145, NULL, 'CREACION', 'CRUD', 'roles', 3, NULL, '{"id": 3, "nombre": "Personal de control", "_registro": "Personal de control", "deleted_at": null, "descripcion": "Personal de control de ingreso en exámenes", "_referencias": {}, "es_plantilla": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (146, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 3, "_registro": "Ver examenes asignados (Control) · Personal de control", "permiso_id": 23, "_referencias": {"rol_id": "Personal de control", "permiso_id": "Ver examenes asignados (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "permiso_id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (147, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 3, "_registro": "Escanear QR de estudiantes (Control) · Personal de control", "permiso_id": 24, "_referencias": {"rol_id": "Personal de control", "permiso_id": "Escanear QR de estudiantes (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "permiso_id": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (148, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 3, "_registro": "Registro manual de ingreso (Control) · Personal de control", "permiso_id": 25, "_referencias": {"rol_id": "Personal de control", "permiso_id": "Registro manual de ingreso (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "permiso_id": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (149, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 3, "_registro": "Ver lista de ingresos del examen · Personal de control", "permiso_id": 26, "_referencias": {"rol_id": "Personal de control", "permiso_id": "Ver lista de ingresos del examen"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "permiso_id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (150, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 3, "_registro": "Ver incidencias del examen · Personal de control", "permiso_id": 27, "_referencias": {"rol_id": "Personal de control", "permiso_id": "Ver incidencias del examen"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "permiso_id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (151, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 3, "_registro": "Registrar incidencias de ingreso · Personal de control", "permiso_id": 28, "_referencias": {"rol_id": "Personal de control", "permiso_id": "Registrar incidencias de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "permiso_id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (152, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 3, "_registro": "Control de ingreso · Personal de control", "modulo_id": 8, "_referencias": {"rol_id": "Personal de control", "modulo_id": "Control de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "modulo_id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (153, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 3, "_registro": "Registro de ingresos · Personal de control", "modulo_id": 9, "_referencias": {"rol_id": "Personal de control", "modulo_id": "Registro de ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "modulo_id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (154, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 3, "_registro": "Incidencias · Personal de control", "modulo_id": 10, "_referencias": {"rol_id": "Personal de control", "modulo_id": "Incidencias"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "modulo_id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (155, NULL, 'CREACION', 'CRUD', 'roles', 4, NULL, '{"id": 4, "nombre": "Administrador", "_registro": "Administrador", "deleted_at": null, "descripcion": "Gestión operativa del sistema ExaControl", "_referencias": {}, "es_plantilla": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (156, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver listado de usuarios · Administrador", "permiso_id": 1, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver listado de usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (157, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Crear nuevos usuarios · Administrador", "permiso_id": 2, "_referencias": {"rol_id": "Administrador", "permiso_id": "Crear nuevos usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (158, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Editar usuarios existentes · Administrador", "permiso_id": 3, "_referencias": {"rol_id": "Administrador", "permiso_id": "Editar usuarios existentes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (159, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Desactivar/dar de baja usuarios · Administrador", "permiso_id": 4, "_referencias": {"rol_id": "Administrador", "permiso_id": "Desactivar/dar de baja usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (160, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver listado de roles · Administrador", "permiso_id": 5, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver listado de roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (161, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Crear nuevos roles · Administrador", "permiso_id": 6, "_referencias": {"rol_id": "Administrador", "permiso_id": "Crear nuevos roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (162, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Editar roles existentes · Administrador", "permiso_id": 7, "_referencias": {"rol_id": "Administrador", "permiso_id": "Editar roles existentes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (163, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Eliminar roles dinamicos · Administrador", "permiso_id": 8, "_referencias": {"rol_id": "Administrador", "permiso_id": "Eliminar roles dinamicos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (164, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver listado de examenes · Administrador", "permiso_id": 9, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver listado de examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (165, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Crear nuevos examenes · Administrador", "permiso_id": 10, "_referencias": {"rol_id": "Administrador", "permiso_id": "Crear nuevos examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (166, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Editar examenes · Administrador", "permiso_id": 11, "_referencias": {"rol_id": "Administrador", "permiso_id": "Editar examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (167, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Eliminar examenes · Administrador", "permiso_id": 12, "_referencias": {"rol_id": "Administrador", "permiso_id": "Eliminar examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (168, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver listado de estudiantes · Administrador", "permiso_id": 13, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver listado de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (169, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Cargar padron de estudiantes · Administrador", "permiso_id": 14, "_referencias": {"rol_id": "Administrador", "permiso_id": "Cargar padron de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (170, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Habilitar/inhabilitar estudiantes · Administrador", "permiso_id": 15, "_referencias": {"rol_id": "Administrador", "permiso_id": "Habilitar/inhabilitar estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (171, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver bitacora de auditoria · Administrador", "permiso_id": 16, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver bitacora de auditoria"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (172, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver listado de ambientes · Administrador", "permiso_id": 17, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver listado de ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (173, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Editar ambientes (Admin) · Administrador", "permiso_id": 18, "_referencias": {"rol_id": "Administrador", "permiso_id": "Editar ambientes (Admin)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (174, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Registrar reserva de ambiente (Docente) · Administrador", "permiso_id": 19, "_referencias": {"rol_id": "Administrador", "permiso_id": "Registrar reserva de ambiente (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (175, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Cancelar reserva de ambiente (Docente) · Administrador", "permiso_id": 20, "_referencias": {"rol_id": "Administrador", "permiso_id": "Cancelar reserva de ambiente (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (176, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver examenes habilitados (Estudiante) · Administrador", "permiso_id": 21, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver examenes habilitados (Estudiante)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (177, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Generar codigo QR de ingreso (Estudiante) · Administrador", "permiso_id": 22, "_referencias": {"rol_id": "Administrador", "permiso_id": "Generar codigo QR de ingreso (Estudiante)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (178, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver examenes asignados (Control) · Administrador", "permiso_id": 23, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver examenes asignados (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (179, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Escanear QR de estudiantes (Control) · Administrador", "permiso_id": 24, "_referencias": {"rol_id": "Administrador", "permiso_id": "Escanear QR de estudiantes (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (180, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Registro manual de ingreso (Control) · Administrador", "permiso_id": 25, "_referencias": {"rol_id": "Administrador", "permiso_id": "Registro manual de ingreso (Control)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (181, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver lista de ingresos del examen · Administrador", "permiso_id": 26, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver lista de ingresos del examen"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (182, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver incidencias del examen · Administrador", "permiso_id": 27, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver incidencias del examen"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (183, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Registrar incidencias de ingreso · Administrador", "permiso_id": 28, "_referencias": {"rol_id": "Administrador", "permiso_id": "Registrar incidencias de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (184, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver nomina de colaboradores (Docente) · Administrador", "permiso_id": 29, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver nomina de colaboradores (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 29}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (185, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Solicitar colaborador (Docente) · Administrador", "permiso_id": 30, "_referencias": {"rol_id": "Administrador", "permiso_id": "Solicitar colaborador (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 30}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (186, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Asignar colaborador a examen (Docente) · Administrador", "permiso_id": 31, "_referencias": {"rol_id": "Administrador", "permiso_id": "Asignar colaborador a examen (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 31}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (187, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Desasignar colaborador de examen (Docente) · Administrador", "permiso_id": 32, "_referencias": {"rol_id": "Administrador", "permiso_id": "Desasignar colaborador de examen (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 32}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (188, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Dar de baja colaborador de la nomina (Docente) · Administrador", "permiso_id": 33, "_referencias": {"rol_id": "Administrador", "permiso_id": "Dar de baja colaborador de la nomina (Docente)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 33}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (189, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver solicitudes de colaboracion (Administrador) · Administrador", "permiso_id": 34, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver solicitudes de colaboracion (Administrador)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 34}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (190, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Aprobar/rechazar solicitudes (Administrador) · Administrador", "permiso_id": 35, "_referencias": {"rol_id": "Administrador", "permiso_id": "Aprobar/rechazar solicitudes (Administrador)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 35}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (191, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Ver expulsiones de estudiantes · Administrador", "permiso_id": 36, "_referencias": {"rol_id": "Administrador", "permiso_id": "Ver expulsiones de estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 36}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (192, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Registrar expulsion de estudiante · Administrador", "permiso_id": 37, "_referencias": {"rol_id": "Administrador", "permiso_id": "Registrar expulsion de estudiante"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (193, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Descargar reporte de ingresos del examen (HU17) · Administrador", "permiso_id": 38, "_referencias": {"rol_id": "Administrador", "permiso_id": "Descargar reporte de ingresos del examen (HU17)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (194, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Descargar reporte de observaciones del examen (HU18) · Administrador", "permiso_id": 39, "_referencias": {"rol_id": "Administrador", "permiso_id": "Descargar reporte de observaciones del examen (HU18)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (195, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 4, "_registro": "Registrar ingreso por caso excepcional (HU20) · Administrador", "permiso_id": 40, "_referencias": {"rol_id": "Administrador", "permiso_id": "Registrar ingreso por caso excepcional (HU20)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "permiso_id": 40}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (196, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Usuarios · Administrador", "modulo_id": 1, "_referencias": {"rol_id": "Administrador", "modulo_id": "Usuarios"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (197, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Roles · Administrador", "modulo_id": 2, "_referencias": {"rol_id": "Administrador", "modulo_id": "Roles"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (198, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Examenes · Administrador", "modulo_id": 3, "_referencias": {"rol_id": "Administrador", "modulo_id": "Examenes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (199, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Estudiantes · Administrador", "modulo_id": 4, "_referencias": {"rol_id": "Administrador", "modulo_id": "Estudiantes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (200, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Auditoria · Administrador", "modulo_id": 5, "_referencias": {"rol_id": "Administrador", "modulo_id": "Auditoria"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (201, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Ambientes · Administrador", "modulo_id": 6, "_referencias": {"rol_id": "Administrador", "modulo_id": "Ambientes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (202, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Portal Estudiante · Administrador", "modulo_id": 7, "_referencias": {"rol_id": "Administrador", "modulo_id": "Portal Estudiante"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (203, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Control de ingreso · Administrador", "modulo_id": 8, "_referencias": {"rol_id": "Administrador", "modulo_id": "Control de ingreso"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (204, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Registro de ingresos · Administrador", "modulo_id": 9, "_referencias": {"rol_id": "Administrador", "modulo_id": "Registro de ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (205, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Incidencias · Administrador", "modulo_id": 10, "_referencias": {"rol_id": "Administrador", "modulo_id": "Incidencias"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (206, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Colaboradores · Administrador", "modulo_id": 11, "_referencias": {"rol_id": "Administrador", "modulo_id": "Colaboradores"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (207, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Expulsiones · Administrador", "modulo_id": 12, "_referencias": {"rol_id": "Administrador", "modulo_id": "Expulsiones"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (208, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Ingresos · Administrador", "modulo_id": 13, "_referencias": {"rol_id": "Administrador", "modulo_id": "Ingresos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (209, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Observaciones · Administrador", "modulo_id": 14, "_referencias": {"rol_id": "Administrador", "modulo_id": "Observaciones"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (210, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 4, "_registro": "Casos Excepcionales · Administrador", "modulo_id": 15, "_referencias": {"rol_id": "Administrador", "modulo_id": "Casos Excepcionales"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 4, "modulo_id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (211, NULL, 'CREACION', 'CRUD', 'roles', 5, NULL, '{"id": 5, "nombre": "Estudiante", "_registro": "Estudiante", "deleted_at": null, "descripcion": "Acceso al portal estudiantil", "_referencias": {}, "es_plantilla": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (212, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 5, "_registro": "Ver examenes habilitados (Estudiante) · Estudiante", "permiso_id": 21, "_referencias": {"rol_id": "Estudiante", "permiso_id": "Ver examenes habilitados (Estudiante)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "permiso_id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (213, NULL, 'CREACION', 'CRUD', 'rol_permiso', NULL, NULL, '{"rol_id": 5, "_registro": "Generar codigo QR de ingreso (Estudiante) · Estudiante", "permiso_id": 22, "_referencias": {"rol_id": "Estudiante", "permiso_id": "Generar codigo QR de ingreso (Estudiante)"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "permiso_id": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (214, NULL, 'CREACION', 'CRUD', 'rol_modulo', NULL, NULL, '{"rol_id": 5, "_registro": "Portal Estudiante · Estudiante", "modulo_id": 7, "_referencias": {"rol_id": "Estudiante", "modulo_id": "Portal Estudiante"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "modulo_id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (215, NULL, 'CREACION', 'CRUD', 'usuarios', 1, NULL, '{"id": 1, "email": "admin@exacontrol.com", "nombre": "Admin", "apellido": "ExaControl", "telefono": null, "_registro": "Admin ExaControl · admin@exacontrol.com", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (216, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 1, "_registro": "Administrador Total · Admin ExaControl", "usuario_id": 1, "_referencias": {"rol_id": "Administrador Total", "usuario_id": "Admin ExaControl"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 1, "usuario_id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (217, NULL, 'CREACION', 'CRUD', 'usuarios', 2, NULL, '{"id": 2, "email": "j.perez@umss.edu.bo", "nombre": "Juan", "apellido": "Perez Condori", "telefono": null, "_registro": "Juan Perez Condori · j.perez@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (218, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 3, "_registro": "Personal de control · Juan Perez Condori", "usuario_id": 2, "_referencias": {"rol_id": "Personal de control", "usuario_id": "Juan Perez Condori"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "usuario_id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (219, NULL, 'CREACION', 'CRUD', 'horario_fijo', 1, NULL, '{"id": 1, "hora_fin": "08:15:00", "hora_ini": "06:45:00", "_registro": "Periodo 1", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 1"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (220, NULL, 'CREACION', 'CRUD', 'horario_fijo', 2, NULL, '{"id": 2, "hora_fin": "09:45:00", "hora_ini": "08:15:00", "_registro": "Periodo 2", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 2"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (221, NULL, 'CREACION', 'CRUD', 'horario_fijo', 3, NULL, '{"id": 3, "hora_fin": "11:15:00", "hora_ini": "09:45:00", "_registro": "Periodo 3", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 3"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (222, NULL, 'CREACION', 'CRUD', 'horario_fijo', 4, NULL, '{"id": 4, "hora_fin": "12:45:00", "hora_ini": "11:15:00", "_registro": "Periodo 4", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 4"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (223, NULL, 'CREACION', 'CRUD', 'horario_fijo', 5, NULL, '{"id": 5, "hora_fin": "14:15:00", "hora_ini": "12:45:00", "_registro": "Periodo 5", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 5"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (224, NULL, 'CREACION', 'CRUD', 'horario_fijo', 6, NULL, '{"id": 6, "hora_fin": "15:45:00", "hora_ini": "14:15:00", "_registro": "Periodo 6", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 6"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (225, NULL, 'CREACION', 'CRUD', 'horario_fijo', 7, NULL, '{"id": 7, "hora_fin": "17:15:00", "hora_ini": "15:45:00", "_registro": "Periodo 7", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 7"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (226, NULL, 'CREACION', 'CRUD', 'horario_fijo', 8, NULL, '{"id": 8, "hora_fin": "18:45:00", "hora_ini": "17:15:00", "_registro": "Periodo 8", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 8"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (227, NULL, 'CREACION', 'CRUD', 'horario_fijo', 9, NULL, '{"id": 9, "hora_fin": "20:15:00", "hora_ini": "18:45:00", "_registro": "Periodo 9", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 9"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (228, NULL, 'CREACION', 'CRUD', 'horario_fijo', 10, NULL, '{"id": 10, "hora_fin": "21:45:00", "hora_ini": "20:15:00", "_registro": "Periodo 10", "dia_semana": null, "_referencias": {}, "periodo_nombre": "Periodo 10"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (229, NULL, 'CREACION', 'CRUD', 'tipo_aula', 1, NULL, '{"id": 1, "nombre": "Aula", "_registro": "Aula", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (230, NULL, 'CREACION', 'CRUD', 'tipo_aula', 2, NULL, '{"id": 2, "nombre": "Laboratorio", "_registro": "Laboratorio", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (231, NULL, 'CREACION', 'CRUD', 'tipo_aula', 3, NULL, '{"id": 3, "nombre": "Auditorio", "_registro": "Auditorio", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (232, NULL, 'CREACION', 'CRUD', 'tipo_aula', 4, NULL, '{"id": 4, "nombre": "Sala de conferencias", "_registro": "Sala de conferencias", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (233, NULL, 'CREACION', 'CRUD', 'facultades', 1, NULL, '{"id": 1, "nombre": "Facultad de Ciencias y Tecnología (FCyT)", "_registro": "Facultad de Ciencias y Tecnología (FCyT)", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (234, NULL, 'CREACION', 'CRUD', 'ambientes', 1, NULL, '{"id": 1, "nombre": "Laboratorio Informática 1 (FCyT)", "_registro": "Laboratorio Informática 1 (FCyT)", "capacidad": 40, "estadoAula": "DISPONIBLE", "id_facultad": 1, "id_tipoAula": 2, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)", "id_tipoAula": "Laboratorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (281, NULL, 'CREACION', 'CRUD', 'materias', 20, NULL, '{"id": 20, "sigla": "ARQ-SW", "nombre": "Arquitectura de Software", "_registro": "Arquitectura de Software · ARQ-SW", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (235, NULL, 'CREACION', 'CRUD', 'ambientes', 2, NULL, '{"id": 2, "nombre": "Laboratorio Informática 2 (FCyT)", "_registro": "Laboratorio Informática 2 (FCyT)", "capacidad": 40, "estadoAula": "DISPONIBLE", "id_facultad": 1, "id_tipoAula": 2, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)", "id_tipoAula": "Laboratorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (236, NULL, 'CREACION', 'CRUD', 'ambientes', 3, NULL, '{"id": 3, "nombre": "Aula A-101 (FCyT)", "_registro": "Aula A-101 (FCyT)", "capacidad": 60, "estadoAula": "DISPONIBLE", "id_facultad": 1, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (237, NULL, 'CREACION', 'CRUD', 'ambientes', 4, NULL, '{"id": 4, "nombre": "Aula A-102 (FCyT)", "_registro": "Aula A-102 (FCyT)", "capacidad": 60, "estadoAula": "DISPONIBLE", "id_facultad": 1, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (238, NULL, 'CREACION', 'CRUD', 'ambientes', 5, NULL, '{"id": 5, "nombre": "Aula B-201 (FCyT)", "_registro": "Aula B-201 (FCyT)", "capacidad": 80, "estadoAula": "DISPONIBLE", "id_facultad": 1, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (239, NULL, 'CREACION', 'CRUD', 'ambientes', 6, NULL, '{"id": 6, "nombre": "Aula B-202 (FCyT)", "_registro": "Aula B-202 (FCyT)", "capacidad": 80, "estadoAula": "DISPONIBLE", "id_facultad": 1, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (240, NULL, 'CREACION', 'CRUD', 'ambientes', 7, NULL, '{"id": 7, "nombre": "Auditorio FCyT", "_registro": "Auditorio FCyT", "capacidad": 200, "estadoAula": "DISPONIBLE", "id_facultad": 1, "id_tipoAula": 3, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)", "id_tipoAula": "Auditorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (241, NULL, 'CREACION', 'CRUD', 'carreras', 1, NULL, '{"id": 1, "nombre": "Ingeniería de Sistemas", "_registro": "Ingeniería de Sistemas", "id_facultad": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (242, NULL, 'CREACION', 'CRUD', 'materias', 1, NULL, '{"id": 1, "sigla": "ALG", "nombre": "Algoritmos y Programación", "_registro": "Algoritmos y Programación · ALG", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (243, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Algoritmos y Programación · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 1, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Algoritmos y Programación · ALG"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (244, NULL, 'CREACION', 'CRUD', 'materias', 2, NULL, '{"id": 2, "sigla": "BD1", "nombre": "Bases de Datos I", "_registro": "Bases de Datos I · BD1", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (245, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Bases de Datos I · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 2, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Bases de Datos I · BD1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (246, NULL, 'CREACION', 'CRUD', 'materias', 3, NULL, '{"id": 3, "sigla": "BD2", "nombre": "Bases de Datos II", "_registro": "Bases de Datos II · BD2", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (247, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Bases de Datos II · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 3, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Bases de Datos II · BD2"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (248, NULL, 'CREACION', 'CRUD', 'materias', 4, NULL, '{"id": 4, "sigla": "ISW1", "nombre": "Ingeniería de Software I", "_registro": "Ingeniería de Software I · ISW1", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (249, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Ingeniería de Software I · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 4, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Ingeniería de Software I · ISW1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (250, NULL, 'CREACION', 'CRUD', 'materias', 5, NULL, '{"id": 5, "sigla": "ISW2", "nombre": "Ingeniería de Software II", "_registro": "Ingeniería de Software II · ISW2", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (251, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Ingeniería de Software II · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 5, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Ingeniería de Software II · ISW2"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (252, NULL, 'CREACION', 'CRUD', 'materias', 6, NULL, '{"id": 6, "sigla": "SO", "nombre": "Sistemas Operativos", "_registro": "Sistemas Operativos · SO", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (253, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Sistemas Operativos · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 6, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Sistemas Operativos · SO"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (254, NULL, 'CREACION', 'CRUD', 'materias', 7, NULL, '{"id": 7, "sigla": "REDES", "nombre": "Redes de Computadoras", "_registro": "Redes de Computadoras · REDES", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (255, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Redes de Computadoras · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 7, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Redes de Computadoras · REDES"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (256, NULL, 'CREACION', 'CRUD', 'materias', 8, NULL, '{"id": 8, "sigla": "IA1", "nombre": "Inteligencia Artificial I", "_registro": "Inteligencia Artificial I · IA1", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (257, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Inteligencia Artificial I · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 8, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Inteligencia Artificial I · IA1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (258, NULL, 'CREACION', 'CRUD', 'materias', 9, NULL, '{"id": 9, "sigla": "CALCI", "nombre": "Cálculo I", "_registro": "Cálculo I · CALCI", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (259, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Cálculo I · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 9, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Cálculo I · CALCI"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (260, NULL, 'CREACION', 'CRUD', 'materias', 10, NULL, '{"id": 10, "sigla": "CALCII", "nombre": "Cálculo II", "_registro": "Cálculo II · CALCII", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (261, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Cálculo II · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 10, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Cálculo II · CALCII"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (262, NULL, 'CREACION', 'CRUD', 'materias', 11, NULL, '{"id": 11, "sigla": "ALG-LIN", "nombre": "Álgebra Lineal", "_registro": "Álgebra Lineal · ALG-LIN", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (263, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Álgebra Lineal · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 11, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Álgebra Lineal · ALG-LIN"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (264, NULL, 'CREACION', 'CRUD', 'materias', 12, NULL, '{"id": 12, "sigla": "PROB", "nombre": "Probabilidad y Estadística", "_registro": "Probabilidad y Estadística · PROB", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (265, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Probabilidad y Estadística · Ingeniería de Sistemas", "id_carrera": 1, "id_materia": 12, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_materia": "Probabilidad y Estadística · PROB"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 1, "id_materia": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (266, NULL, 'CREACION', 'CRUD', 'carreras', 2, NULL, '{"id": 2, "nombre": "Ingeniería Informática", "_registro": "Ingeniería Informática", "id_facultad": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (267, NULL, 'CREACION', 'CRUD', 'materias', 13, NULL, '{"id": 13, "sigla": "PROG-F", "nombre": "Programación Funcional", "_registro": "Programación Funcional · PROG-F", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (268, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Programación Funcional · Ingeniería Informática", "id_carrera": 2, "id_materia": 13, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Programación Funcional · PROG-F"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (269, NULL, 'CREACION', 'CRUD', 'materias', 14, NULL, '{"id": 14, "sigla": "PROG-W", "nombre": "Programación Web", "_registro": "Programación Web · PROG-W", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (270, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Programación Web · Ingeniería Informática", "id_carrera": 2, "id_materia": 14, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Programación Web · PROG-W"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (271, NULL, 'CREACION', 'CRUD', 'materias', 15, NULL, '{"id": 15, "sigla": "SI1", "nombre": "Sistemas de Información I", "_registro": "Sistemas de Información I · SI1", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (272, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Sistemas de Información I · Ingeniería Informática", "id_carrera": 2, "id_materia": 15, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Sistemas de Información I · SI1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (273, NULL, 'CREACION', 'CRUD', 'materias', 16, NULL, '{"id": 16, "sigla": "SI2", "nombre": "Sistemas de Información II", "_registro": "Sistemas de Información II · SI2", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (274, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Sistemas de Información II · Ingeniería Informática", "id_carrera": 2, "id_materia": 16, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Sistemas de Información II · SI2"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (275, NULL, 'CREACION', 'CRUD', 'materias', 17, NULL, '{"id": 17, "sigla": "IA2", "nombre": "Inteligencia Artificial II", "_registro": "Inteligencia Artificial II · IA2", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (276, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Inteligencia Artificial II · Ingeniería Informática", "id_carrera": 2, "id_materia": 17, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Inteligencia Artificial II · IA2"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (277, NULL, 'CREACION', 'CRUD', 'materias', 18, NULL, '{"id": 18, "sigla": "CD", "nombre": "Ciencia de Datos", "_registro": "Ciencia de Datos · CD", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (278, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Ciencia de Datos · Ingeniería Informática", "id_carrera": 2, "id_materia": 18, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Ciencia de Datos · CD"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (279, NULL, 'CREACION', 'CRUD', 'materias', 19, NULL, '{"id": 19, "sigla": "ML", "nombre": "Machine Learning", "_registro": "Machine Learning · ML", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (280, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Machine Learning · Ingeniería Informática", "id_carrera": 2, "id_materia": 19, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Machine Learning · ML"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (282, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Arquitectura de Software · Ingeniería Informática", "id_carrera": 2, "id_materia": 20, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Arquitectura de Software · ARQ-SW"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (283, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Cálculo I · Ingeniería Informática", "id_carrera": 2, "id_materia": 9, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Cálculo I · CALCI"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (284, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Bases de Datos I · Ingeniería Informática", "id_carrera": 2, "id_materia": 2, "_referencias": {"id_carrera": "Ingeniería Informática", "id_materia": "Bases de Datos I · BD1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 2, "id_materia": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (285, NULL, 'CREACION', 'CRUD', 'carreras', 3, NULL, '{"id": 3, "nombre": "Ingeniería Civil", "_registro": "Ingeniería Civil", "id_facultad": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (286, NULL, 'CREACION', 'CRUD', 'materias', 21, NULL, '{"id": 21, "sigla": "EST1", "nombre": "Estática", "_registro": "Estática · EST1", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (287, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Estática · Ingeniería Civil", "id_carrera": 3, "id_materia": 21, "_referencias": {"id_carrera": "Ingeniería Civil", "id_materia": "Estática · EST1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 3, "id_materia": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (288, NULL, 'CREACION', 'CRUD', 'materias', 22, NULL, '{"id": 22, "sigla": "DIN", "nombre": "Dinámica", "_registro": "Dinámica · DIN", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (289, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Dinámica · Ingeniería Civil", "id_carrera": 3, "id_materia": 22, "_referencias": {"id_carrera": "Ingeniería Civil", "id_materia": "Dinámica · DIN"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 3, "id_materia": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (290, NULL, 'CREACION', 'CRUD', 'materias', 23, NULL, '{"id": 23, "sigla": "HORMIG", "nombre": "Hormigón Armado", "_registro": "Hormigón Armado · HORMIG", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (291, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Hormigón Armado · Ingeniería Civil", "id_carrera": 3, "id_materia": 23, "_referencias": {"id_carrera": "Ingeniería Civil", "id_materia": "Hormigón Armado · HORMIG"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 3, "id_materia": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (292, NULL, 'CREACION', 'CRUD', 'materias', 24, NULL, '{"id": 24, "sigla": "HIDRO", "nombre": "Hidráulica", "_registro": "Hidráulica · HIDRO", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (293, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Hidráulica · Ingeniería Civil", "id_carrera": 3, "id_materia": 24, "_referencias": {"id_carrera": "Ingeniería Civil", "id_materia": "Hidráulica · HIDRO"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 3, "id_materia": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (294, NULL, 'CREACION', 'CRUD', 'materias', 25, NULL, '{"id": 25, "sigla": "SUELOS", "nombre": "Mecánica de Suelos", "_registro": "Mecánica de Suelos · SUELOS", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (295, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Mecánica de Suelos · Ingeniería Civil", "id_carrera": 3, "id_materia": 25, "_referencias": {"id_carrera": "Ingeniería Civil", "id_materia": "Mecánica de Suelos · SUELOS"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 3, "id_materia": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (296, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Cálculo I · Ingeniería Civil", "id_carrera": 3, "id_materia": 9, "_referencias": {"id_carrera": "Ingeniería Civil", "id_materia": "Cálculo I · CALCI"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 3, "id_materia": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (297, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Cálculo II · Ingeniería Civil", "id_carrera": 3, "id_materia": 10, "_referencias": {"id_carrera": "Ingeniería Civil", "id_materia": "Cálculo II · CALCII"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 3, "id_materia": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (298, NULL, 'CREACION', 'CRUD', 'carreras', 4, NULL, '{"id": 4, "nombre": "Ingeniería Electrónica", "_registro": "Ingeniería Electrónica", "id_facultad": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (299, NULL, 'CREACION', 'CRUD', 'materias', 26, NULL, '{"id": 26, "sigla": "CIR1", "nombre": "Circuitos Eléctricos I", "_registro": "Circuitos Eléctricos I · CIR1", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (300, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Circuitos Eléctricos I · Ingeniería Electrónica", "id_carrera": 4, "id_materia": 26, "_referencias": {"id_carrera": "Ingeniería Electrónica", "id_materia": "Circuitos Eléctricos I · CIR1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 4, "id_materia": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (301, NULL, 'CREACION', 'CRUD', 'materias', 27, NULL, '{"id": 27, "sigla": "ELECT", "nombre": "Electrónica Analógica", "_registro": "Electrónica Analógica · ELECT", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (302, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Electrónica Analógica · Ingeniería Electrónica", "id_carrera": 4, "id_materia": 27, "_referencias": {"id_carrera": "Ingeniería Electrónica", "id_materia": "Electrónica Analógica · ELECT"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 4, "id_materia": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (303, NULL, 'CREACION', 'CRUD', 'materias', 28, NULL, '{"id": 28, "sigla": "DIGI", "nombre": "Electrónica Digital", "_registro": "Electrónica Digital · DIGI", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (304, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Electrónica Digital · Ingeniería Electrónica", "id_carrera": 4, "id_materia": 28, "_referencias": {"id_carrera": "Ingeniería Electrónica", "id_materia": "Electrónica Digital · DIGI"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 4, "id_materia": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (305, NULL, 'CREACION', 'CRUD', 'materias', 29, NULL, '{"id": 29, "sigla": "MICRO", "nombre": "Microprocesadores", "_registro": "Microprocesadores · MICRO", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 29}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (306, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Microprocesadores · Ingeniería Electrónica", "id_carrera": 4, "id_materia": 29, "_referencias": {"id_carrera": "Ingeniería Electrónica", "id_materia": "Microprocesadores · MICRO"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 4, "id_materia": 29}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (307, NULL, 'CREACION', 'CRUD', 'materias', 30, NULL, '{"id": 30, "sigla": "CTRL", "nombre": "Control Automático", "_registro": "Control Automático · CTRL", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 30}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (308, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Control Automático · Ingeniería Electrónica", "id_carrera": 4, "id_materia": 30, "_referencias": {"id_carrera": "Ingeniería Electrónica", "id_materia": "Control Automático · CTRL"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 4, "id_materia": 30}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (309, NULL, 'CREACION', 'CRUD', 'carreras', 5, NULL, '{"id": 5, "nombre": "Ingeniería Química", "_registro": "Ingeniería Química", "id_facultad": 1, "_referencias": {"id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (310, NULL, 'CREACION', 'CRUD', 'materias', 31, NULL, '{"id": 31, "sigla": "QIM-ORG", "nombre": "Química Orgánica", "_registro": "Química Orgánica · QIM-ORG", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 31}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (311, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Química Orgánica · Ingeniería Química", "id_carrera": 5, "id_materia": 31, "_referencias": {"id_carrera": "Ingeniería Química", "id_materia": "Química Orgánica · QIM-ORG"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 5, "id_materia": 31}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (312, NULL, 'CREACION', 'CRUD', 'materias', 32, NULL, '{"id": 32, "sigla": "QIM-ING", "nombre": "Química Inorgánica", "_registro": "Química Inorgánica · QIM-ING", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 32}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (313, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Química Inorgánica · Ingeniería Química", "id_carrera": 5, "id_materia": 32, "_referencias": {"id_carrera": "Ingeniería Química", "id_materia": "Química Inorgánica · QIM-ING"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 5, "id_materia": 32}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (314, NULL, 'CREACION', 'CRUD', 'materias', 33, NULL, '{"id": 33, "sigla": "TERM", "nombre": "Termodinámica Química", "_registro": "Termodinámica Química · TERM", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 33}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (315, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Termodinámica Química · Ingeniería Química", "id_carrera": 5, "id_materia": 33, "_referencias": {"id_carrera": "Ingeniería Química", "id_materia": "Termodinámica Química · TERM"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 5, "id_materia": 33}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (316, NULL, 'CREACION', 'CRUD', 'materias', 34, NULL, '{"id": 34, "sigla": "OP-UNIT", "nombre": "Operaciones Unitarias", "_registro": "Operaciones Unitarias · OP-UNIT", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 34}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (317, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Operaciones Unitarias · Ingeniería Química", "id_carrera": 5, "id_materia": 34, "_referencias": {"id_carrera": "Ingeniería Química", "id_materia": "Operaciones Unitarias · OP-UNIT"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 5, "id_materia": 34}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (318, NULL, 'CREACION', 'CRUD', 'facultades', 2, NULL, '{"id": 2, "nombre": "Facultad de Ciencias Económicas (FCE)", "_registro": "Facultad de Ciencias Económicas (FCE)", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (319, NULL, 'CREACION', 'CRUD', 'ambientes', 8, NULL, '{"id": 8, "nombre": "Aula 101 (FCE)", "_registro": "Aula 101 (FCE)", "capacidad": 70, "estadoAula": "DISPONIBLE", "id_facultad": 2, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Ciencias Económicas (FCE)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (320, NULL, 'CREACION', 'CRUD', 'ambientes', 9, NULL, '{"id": 9, "nombre": "Aula 102 (FCE)", "_registro": "Aula 102 (FCE)", "capacidad": 70, "estadoAula": "DISPONIBLE", "id_facultad": 2, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Ciencias Económicas (FCE)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (321, NULL, 'CREACION', 'CRUD', 'ambientes', 10, NULL, '{"id": 10, "nombre": "Sala de Cómputo FCE", "_registro": "Sala de Cómputo FCE", "capacidad": 35, "estadoAula": "DISPONIBLE", "id_facultad": 2, "id_tipoAula": 2, "_referencias": {"id_facultad": "Facultad de Ciencias Económicas (FCE)", "id_tipoAula": "Laboratorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (322, NULL, 'CREACION', 'CRUD', 'ambientes', 11, NULL, '{"id": 11, "nombre": "Auditorio FCE", "_registro": "Auditorio FCE", "capacidad": 180, "estadoAula": "DISPONIBLE", "id_facultad": 2, "id_tipoAula": 3, "_referencias": {"id_facultad": "Facultad de Ciencias Económicas (FCE)", "id_tipoAula": "Auditorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (323, NULL, 'CREACION', 'CRUD', 'carreras', 6, NULL, '{"id": 6, "nombre": "Administración de Empresas", "_registro": "Administración de Empresas", "id_facultad": 2, "_referencias": {"id_facultad": "Facultad de Ciencias Económicas (FCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (324, NULL, 'CREACION', 'CRUD', 'materias', 35, NULL, '{"id": 35, "sigla": "ADM1", "nombre": "Administración I", "_registro": "Administración I · ADM1", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 35}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (325, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Administración I · Administración de Empresas", "id_carrera": 6, "id_materia": 35, "_referencias": {"id_carrera": "Administración de Empresas", "id_materia": "Administración I · ADM1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 6, "id_materia": 35}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (326, NULL, 'CREACION', 'CRUD', 'materias', 36, NULL, '{"id": 36, "sigla": "ADM2", "nombre": "Administración II", "_registro": "Administración II · ADM2", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 36}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (327, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Administración II · Administración de Empresas", "id_carrera": 6, "id_materia": 36, "_referencias": {"id_carrera": "Administración de Empresas", "id_materia": "Administración II · ADM2"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 6, "id_materia": 36}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (328, NULL, 'CREACION', 'CRUD', 'materias', 37, NULL, '{"id": 37, "sigla": "CONT1", "nombre": "Contabilidad General", "_registro": "Contabilidad General · CONT1", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (329, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Contabilidad General · Administración de Empresas", "id_carrera": 6, "id_materia": 37, "_referencias": {"id_carrera": "Administración de Empresas", "id_materia": "Contabilidad General · CONT1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 6, "id_materia": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (330, NULL, 'CREACION', 'CRUD', 'materias', 38, NULL, '{"id": 38, "sigla": "MKTG", "nombre": "Fundamentos de Marketing", "_registro": "Fundamentos de Marketing · MKTG", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (331, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Fundamentos de Marketing · Administración de Empresas", "id_carrera": 6, "id_materia": 38, "_referencias": {"id_carrera": "Administración de Empresas", "id_materia": "Fundamentos de Marketing · MKTG"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 6, "id_materia": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (332, NULL, 'CREACION', 'CRUD', 'materias', 39, NULL, '{"id": 39, "sigla": "ECON-MICR", "nombre": "Microeconomía", "_registro": "Microeconomía · ECON-MICR", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (333, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Microeconomía · Administración de Empresas", "id_carrera": 6, "id_materia": 39, "_referencias": {"id_carrera": "Administración de Empresas", "id_materia": "Microeconomía · ECON-MICR"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 6, "id_materia": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (334, NULL, 'CREACION', 'CRUD', 'materias', 40, NULL, '{"id": 40, "sigla": "ECON-MACR", "nombre": "Macroeconomía", "_registro": "Macroeconomía · ECON-MACR", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 40}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (335, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Macroeconomía · Administración de Empresas", "id_carrera": 6, "id_materia": 40, "_referencias": {"id_carrera": "Administración de Empresas", "id_materia": "Macroeconomía · ECON-MACR"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 6, "id_materia": 40}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (336, NULL, 'CREACION', 'CRUD', 'materias', 41, NULL, '{"id": 41, "sigla": "FIN", "nombre": "Finanzas Empresariales", "_registro": "Finanzas Empresariales · FIN", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 41}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (337, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Finanzas Empresariales · Administración de Empresas", "id_carrera": 6, "id_materia": 41, "_referencias": {"id_carrera": "Administración de Empresas", "id_materia": "Finanzas Empresariales · FIN"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 6, "id_materia": 41}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (338, NULL, 'CREACION', 'CRUD', 'carreras', 7, NULL, '{"id": 7, "nombre": "Contaduría Pública", "_registro": "Contaduría Pública", "id_facultad": 2, "_referencias": {"id_facultad": "Facultad de Ciencias Económicas (FCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (339, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Contabilidad General · Contaduría Pública", "id_carrera": 7, "id_materia": 37, "_referencias": {"id_carrera": "Contaduría Pública", "id_materia": "Contabilidad General · CONT1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 7, "id_materia": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (340, NULL, 'CREACION', 'CRUD', 'materias', 42, NULL, '{"id": 42, "sigla": "CONT2", "nombre": "Contabilidad de Costos", "_registro": "Contabilidad de Costos · CONT2", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 42}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (341, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Contabilidad de Costos · Contaduría Pública", "id_carrera": 7, "id_materia": 42, "_referencias": {"id_carrera": "Contaduría Pública", "id_materia": "Contabilidad de Costos · CONT2"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 7, "id_materia": 42}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (342, NULL, 'CREACION', 'CRUD', 'materias', 43, NULL, '{"id": 43, "sigla": "IMP", "nombre": "Tributación y Derecho Tributario", "_registro": "Tributación y Derecho Tributario · IMP", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 43}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (343, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Tributación y Derecho Tributario · Contaduría Pública", "id_carrera": 7, "id_materia": 43, "_referencias": {"id_carrera": "Contaduría Pública", "id_materia": "Tributación y Derecho Tributario · IMP"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 7, "id_materia": 43}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (344, NULL, 'CREACION', 'CRUD', 'materias', 44, NULL, '{"id": 44, "sigla": "AUD", "nombre": "Auditoría Financiera", "_registro": "Auditoría Financiera · AUD", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 44}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (345, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Auditoría Financiera · Contaduría Pública", "id_carrera": 7, "id_materia": 44, "_referencias": {"id_carrera": "Contaduría Pública", "id_materia": "Auditoría Financiera · AUD"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 7, "id_materia": 44}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (346, NULL, 'CREACION', 'CRUD', 'materias', 45, NULL, '{"id": 45, "sigla": "CONT-PUB", "nombre": "Contabilidad Gubernamental", "_registro": "Contabilidad Gubernamental · CONT-PUB", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 45}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (347, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Contabilidad Gubernamental · Contaduría Pública", "id_carrera": 7, "id_materia": 45, "_referencias": {"id_carrera": "Contaduría Pública", "id_materia": "Contabilidad Gubernamental · CONT-PUB"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 7, "id_materia": 45}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (348, NULL, 'CREACION', 'CRUD', 'carreras', 8, NULL, '{"id": 8, "nombre": "Economía", "_registro": "Economía", "id_facultad": 2, "_referencias": {"id_facultad": "Facultad de Ciencias Económicas (FCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (349, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Microeconomía · Economía", "id_carrera": 8, "id_materia": 39, "_referencias": {"id_carrera": "Economía", "id_materia": "Microeconomía · ECON-MICR"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 8, "id_materia": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (350, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Macroeconomía · Economía", "id_carrera": 8, "id_materia": 40, "_referencias": {"id_carrera": "Economía", "id_materia": "Macroeconomía · ECON-MACR"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 8, "id_materia": 40}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (351, NULL, 'CREACION', 'CRUD', 'materias', 46, NULL, '{"id": 46, "sigla": "ECON-INT", "nombre": "Economía Internacional", "_registro": "Economía Internacional · ECON-INT", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 46}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (484, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Valeria Rojas Quiroga", "usuario_id": 15, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Valeria Rojas Quiroga"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (352, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Economía Internacional · Economía", "id_carrera": 8, "id_materia": 46, "_referencias": {"id_carrera": "Economía", "id_materia": "Economía Internacional · ECON-INT"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 8, "id_materia": 46}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (353, NULL, 'CREACION', 'CRUD', 'materias', 47, NULL, '{"id": 47, "sigla": "MAT-ECO", "nombre": "Matemáticas para Economistas", "_registro": "Matemáticas para Economistas · MAT-ECO", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 47}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (354, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Matemáticas para Economistas · Economía", "id_carrera": 8, "id_materia": 47, "_referencias": {"id_carrera": "Economía", "id_materia": "Matemáticas para Economistas · MAT-ECO"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 8, "id_materia": 47}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (355, NULL, 'CREACION', 'CRUD', 'materias', 48, NULL, '{"id": 48, "sigla": "ECON-DES", "nombre": "Economía del Desarrollo", "_registro": "Economía del Desarrollo · ECON-DES", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 48}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (356, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Economía del Desarrollo · Economía", "id_carrera": 8, "id_materia": 48, "_referencias": {"id_carrera": "Economía", "id_materia": "Economía del Desarrollo · ECON-DES"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 8, "id_materia": 48}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (357, NULL, 'CREACION', 'CRUD', 'carreras', 9, NULL, '{"id": 9, "nombre": "Ingeniería Comercial", "_registro": "Ingeniería Comercial", "id_facultad": 2, "_referencias": {"id_facultad": "Facultad de Ciencias Económicas (FCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (358, NULL, 'CREACION', 'CRUD', 'materias', 49, NULL, '{"id": 49, "sigla": "LOG", "nombre": "Logística y Cadena de Suministro", "_registro": "Logística y Cadena de Suministro · LOG", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 49}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (359, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Logística y Cadena de Suministro · Ingeniería Comercial", "id_carrera": 9, "id_materia": 49, "_referencias": {"id_carrera": "Ingeniería Comercial", "id_materia": "Logística y Cadena de Suministro · LOG"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 9, "id_materia": 49}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (360, NULL, 'CREACION', 'CRUD', 'materias', 50, NULL, '{"id": 50, "sigla": "COM-INT", "nombre": "Comercio Internacional", "_registro": "Comercio Internacional · COM-INT", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 50}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (361, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Comercio Internacional · Ingeniería Comercial", "id_carrera": 9, "id_materia": 50, "_referencias": {"id_carrera": "Ingeniería Comercial", "id_materia": "Comercio Internacional · COM-INT"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 9, "id_materia": 50}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (362, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Fundamentos de Marketing · Ingeniería Comercial", "id_carrera": 9, "id_materia": 38, "_referencias": {"id_carrera": "Ingeniería Comercial", "id_materia": "Fundamentos de Marketing · MKTG"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 9, "id_materia": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (363, NULL, 'CREACION', 'CRUD', 'materias', 51, NULL, '{"id": 51, "sigla": "NEGOC", "nombre": "Negociación Empresarial", "_registro": "Negociación Empresarial · NEGOC", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 51}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (364, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Negociación Empresarial · Ingeniería Comercial", "id_carrera": 9, "id_materia": 51, "_referencias": {"id_carrera": "Ingeniería Comercial", "id_materia": "Negociación Empresarial · NEGOC"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 9, "id_materia": 51}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (365, NULL, 'CREACION', 'CRUD', 'facultades', 3, NULL, '{"id": 3, "nombre": "Facultad de Humanidades y Ciencias de la Educación (FHCE)", "_registro": "Facultad de Humanidades y Ciencias de la Educación (FHCE)", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (366, NULL, 'CREACION', 'CRUD', 'ambientes', 12, NULL, '{"id": 12, "nombre": "Aula 201 (FHCE)", "_registro": "Aula 201 (FHCE)", "capacidad": 50, "estadoAula": "DISPONIBLE", "id_facultad": 3, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Humanidades y Ciencias de la Educación (FHCE)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (367, NULL, 'CREACION', 'CRUD', 'ambientes', 13, NULL, '{"id": 13, "nombre": "Aula 202 (FHCE)", "_registro": "Aula 202 (FHCE)", "capacidad": 50, "estadoAula": "DISPONIBLE", "id_facultad": 3, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Humanidades y Ciencias de la Educación (FHCE)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (368, NULL, 'CREACION', 'CRUD', 'ambientes', 14, NULL, '{"id": 14, "nombre": "Laboratorio de Psicología (FHCE)", "_registro": "Laboratorio de Psicología (FHCE)", "capacidad": 25, "estadoAula": "DISPONIBLE", "id_facultad": 3, "id_tipoAula": 2, "_referencias": {"id_facultad": "Facultad de Humanidades y Ciencias de la Educación (FHCE)", "id_tipoAula": "Laboratorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (369, NULL, 'CREACION', 'CRUD', 'carreras', 10, NULL, '{"id": 10, "nombre": "Psicología", "_registro": "Psicología", "id_facultad": 3, "_referencias": {"id_facultad": "Facultad de Humanidades y Ciencias de la Educación (FHCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (370, NULL, 'CREACION', 'CRUD', 'materias', 52, NULL, '{"id": 52, "sigla": "PSI-GEN", "nombre": "Psicología General", "_registro": "Psicología General · PSI-GEN", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 52}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (371, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Psicología General · Psicología", "id_carrera": 10, "id_materia": 52, "_referencias": {"id_carrera": "Psicología", "id_materia": "Psicología General · PSI-GEN"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 10, "id_materia": 52}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (372, NULL, 'CREACION', 'CRUD', 'materias', 53, NULL, '{"id": 53, "sigla": "PSI-SOC", "nombre": "Psicología Social", "_registro": "Psicología Social · PSI-SOC", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 53}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (373, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Psicología Social · Psicología", "id_carrera": 10, "id_materia": 53, "_referencias": {"id_carrera": "Psicología", "id_materia": "Psicología Social · PSI-SOC"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 10, "id_materia": 53}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (374, NULL, 'CREACION', 'CRUD', 'materias', 54, NULL, '{"id": 54, "sigla": "PSI-CLIN", "nombre": "Psicología Clínica", "_registro": "Psicología Clínica · PSI-CLIN", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 54}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (375, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Psicología Clínica · Psicología", "id_carrera": 10, "id_materia": 54, "_referencias": {"id_carrera": "Psicología", "id_materia": "Psicología Clínica · PSI-CLIN"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 10, "id_materia": 54}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (376, NULL, 'CREACION', 'CRUD', 'materias', 55, NULL, '{"id": 55, "sigla": "PSI-EDU", "nombre": "Psicología Educativa", "_registro": "Psicología Educativa · PSI-EDU", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 55}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (377, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Psicología Educativa · Psicología", "id_carrera": 10, "id_materia": 55, "_referencias": {"id_carrera": "Psicología", "id_materia": "Psicología Educativa · PSI-EDU"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 10, "id_materia": 55}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (378, NULL, 'CREACION', 'CRUD', 'materias', 56, NULL, '{"id": 56, "sigla": "NEURO", "nombre": "Neuropsicología", "_registro": "Neuropsicología · NEURO", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 56}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (379, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Neuropsicología · Psicología", "id_carrera": 10, "id_materia": 56, "_referencias": {"id_carrera": "Psicología", "id_materia": "Neuropsicología · NEURO"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 10, "id_materia": 56}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (380, NULL, 'CREACION', 'CRUD', 'materias', 57, NULL, '{"id": 57, "sigla": "EVAL-PSI", "nombre": "Evaluación Psicológica", "_registro": "Evaluación Psicológica · EVAL-PSI", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 57}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (381, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Evaluación Psicológica · Psicología", "id_carrera": 10, "id_materia": 57, "_referencias": {"id_carrera": "Psicología", "id_materia": "Evaluación Psicológica · EVAL-PSI"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 10, "id_materia": 57}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (382, NULL, 'CREACION', 'CRUD', 'carreras', 11, NULL, '{"id": 11, "nombre": "Comunicación Social", "_registro": "Comunicación Social", "id_facultad": 3, "_referencias": {"id_facultad": "Facultad de Humanidades y Ciencias de la Educación (FHCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (383, NULL, 'CREACION', 'CRUD', 'materias', 58, NULL, '{"id": 58, "sigla": "COM-TH", "nombre": "Teorías de la Comunicación", "_registro": "Teorías de la Comunicación · COM-TH", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 58}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (384, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Teorías de la Comunicación · Comunicación Social", "id_carrera": 11, "id_materia": 58, "_referencias": {"id_carrera": "Comunicación Social", "id_materia": "Teorías de la Comunicación · COM-TH"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 11, "id_materia": 58}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (385, NULL, 'CREACION', 'CRUD', 'materias', 59, NULL, '{"id": 59, "sigla": "PERIOD", "nombre": "Periodismo Digital", "_registro": "Periodismo Digital · PERIOD", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 59}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (386, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Periodismo Digital · Comunicación Social", "id_carrera": 11, "id_materia": 59, "_referencias": {"id_carrera": "Comunicación Social", "id_materia": "Periodismo Digital · PERIOD"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 11, "id_materia": 59}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (387, NULL, 'CREACION', 'CRUD', 'materias', 60, NULL, '{"id": 60, "sigla": "PUBLI", "nombre": "Publicidad y Propaganda", "_registro": "Publicidad y Propaganda · PUBLI", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 60}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (388, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Publicidad y Propaganda · Comunicación Social", "id_carrera": 11, "id_materia": 60, "_referencias": {"id_carrera": "Comunicación Social", "id_materia": "Publicidad y Propaganda · PUBLI"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 11, "id_materia": 60}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (389, NULL, 'CREACION', 'CRUD', 'materias', 61, NULL, '{"id": 61, "sigla": "RAD-TV", "nombre": "Producción Radial y Televisiva", "_registro": "Producción Radial y Televisiva · RAD-TV", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 61}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (390, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Producción Radial y Televisiva · Comunicación Social", "id_carrera": 11, "id_materia": 61, "_referencias": {"id_carrera": "Comunicación Social", "id_materia": "Producción Radial y Televisiva · RAD-TV"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 11, "id_materia": 61}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (391, NULL, 'CREACION', 'CRUD', 'carreras', 12, NULL, '{"id": 12, "nombre": "Ciencias de la Educación", "_registro": "Ciencias de la Educación", "id_facultad": 3, "_referencias": {"id_facultad": "Facultad de Humanidades y Ciencias de la Educación (FHCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (392, NULL, 'CREACION', 'CRUD', 'materias', 62, NULL, '{"id": 62, "sigla": "PED", "nombre": "Pedagogía General", "_registro": "Pedagogía General · PED", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 62}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (393, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Pedagogía General · Ciencias de la Educación", "id_carrera": 12, "id_materia": 62, "_referencias": {"id_carrera": "Ciencias de la Educación", "id_materia": "Pedagogía General · PED"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 12, "id_materia": 62}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (394, NULL, 'CREACION', 'CRUD', 'materias', 63, NULL, '{"id": 63, "sigla": "DID", "nombre": "Didáctica", "_registro": "Didáctica · DID", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 63}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (395, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Didáctica · Ciencias de la Educación", "id_carrera": 12, "id_materia": 63, "_referencias": {"id_carrera": "Ciencias de la Educación", "id_materia": "Didáctica · DID"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 12, "id_materia": 63}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (396, NULL, 'CREACION', 'CRUD', 'materias', 64, NULL, '{"id": 64, "sigla": "EVAL-EDU", "nombre": "Evaluación Educativa", "_registro": "Evaluación Educativa · EVAL-EDU", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 64}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (397, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Evaluación Educativa · Ciencias de la Educación", "id_carrera": 12, "id_materia": 64, "_referencias": {"id_carrera": "Ciencias de la Educación", "id_materia": "Evaluación Educativa · EVAL-EDU"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 12, "id_materia": 64}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (398, NULL, 'CREACION', 'CRUD', 'materias', 65, NULL, '{"id": 65, "sigla": "CUR", "nombre": "Currículo y Planificación", "_registro": "Currículo y Planificación · CUR", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 65}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (399, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Currículo y Planificación · Ciencias de la Educación", "id_carrera": 12, "id_materia": 65, "_referencias": {"id_carrera": "Ciencias de la Educación", "id_materia": "Currículo y Planificación · CUR"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 12, "id_materia": 65}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (400, NULL, 'CREACION', 'CRUD', 'facultades', 4, NULL, '{"id": 4, "nombre": "Facultad de Ciencias Jurídicas y Políticas (FCJP)", "_registro": "Facultad de Ciencias Jurídicas y Políticas (FCJP)", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (401, NULL, 'CREACION', 'CRUD', 'ambientes', 15, NULL, '{"id": 15, "nombre": "Aula 301 (FCJP)", "_registro": "Aula 301 (FCJP)", "capacidad": 90, "estadoAula": "DISPONIBLE", "id_facultad": 4, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Ciencias Jurídicas y Políticas (FCJP)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (402, NULL, 'CREACION', 'CRUD', 'ambientes', 16, NULL, '{"id": 16, "nombre": "Aula 302 (FCJP)", "_registro": "Aula 302 (FCJP)", "capacidad": 90, "estadoAula": "DISPONIBLE", "id_facultad": 4, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Ciencias Jurídicas y Políticas (FCJP)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (403, NULL, 'CREACION', 'CRUD', 'ambientes', 17, NULL, '{"id": 17, "nombre": "Sala de Simulación Jurídica (FCJP)", "_registro": "Sala de Simulación Jurídica (FCJP)", "capacidad": 40, "estadoAula": "DISPONIBLE", "id_facultad": 4, "id_tipoAula": 2, "_referencias": {"id_facultad": "Facultad de Ciencias Jurídicas y Políticas (FCJP)", "id_tipoAula": "Laboratorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (404, NULL, 'CREACION', 'CRUD', 'carreras', 13, NULL, '{"id": 13, "nombre": "Derecho", "_registro": "Derecho", "id_facultad": 4, "_referencias": {"id_facultad": "Facultad de Ciencias Jurídicas y Políticas (FCJP)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (405, NULL, 'CREACION', 'CRUD', 'materias', 66, NULL, '{"id": 66, "sigla": "DER-CIV", "nombre": "Derecho Civil I", "_registro": "Derecho Civil I · DER-CIV", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 66}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (406, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Derecho Civil I · Derecho", "id_carrera": 13, "id_materia": 66, "_referencias": {"id_carrera": "Derecho", "id_materia": "Derecho Civil I · DER-CIV"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 13, "id_materia": 66}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (407, NULL, 'CREACION', 'CRUD', 'materias', 67, NULL, '{"id": 67, "sigla": "DER-PEN", "nombre": "Derecho Penal", "_registro": "Derecho Penal · DER-PEN", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 67}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (408, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Derecho Penal · Derecho", "id_carrera": 13, "id_materia": 67, "_referencias": {"id_carrera": "Derecho", "id_materia": "Derecho Penal · DER-PEN"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 13, "id_materia": 67}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (409, NULL, 'CREACION', 'CRUD', 'materias', 68, NULL, '{"id": 68, "sigla": "DER-CON", "nombre": "Derecho Constitucional", "_registro": "Derecho Constitucional · DER-CON", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 68}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (410, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Derecho Constitucional · Derecho", "id_carrera": 13, "id_materia": 68, "_referencias": {"id_carrera": "Derecho", "id_materia": "Derecho Constitucional · DER-CON"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 13, "id_materia": 68}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (411, NULL, 'CREACION', 'CRUD', 'materias', 69, NULL, '{"id": 69, "sigla": "DER-LAB", "nombre": "Derecho Laboral", "_registro": "Derecho Laboral · DER-LAB", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 69}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (412, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Derecho Laboral · Derecho", "id_carrera": 13, "id_materia": 69, "_referencias": {"id_carrera": "Derecho", "id_materia": "Derecho Laboral · DER-LAB"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 13, "id_materia": 69}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (413, NULL, 'CREACION', 'CRUD', 'materias', 70, NULL, '{"id": 70, "sigla": "DER-COM", "nombre": "Derecho Comercial", "_registro": "Derecho Comercial · DER-COM", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 70}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (414, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Derecho Comercial · Derecho", "id_carrera": 13, "id_materia": 70, "_referencias": {"id_carrera": "Derecho", "id_materia": "Derecho Comercial · DER-COM"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 13, "id_materia": 70}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (415, NULL, 'CREACION', 'CRUD', 'materias', 71, NULL, '{"id": 71, "sigla": "PROCE", "nombre": "Derecho Procesal Civil", "_registro": "Derecho Procesal Civil · PROCE", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 71}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (416, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Derecho Procesal Civil · Derecho", "id_carrera": 13, "id_materia": 71, "_referencias": {"id_carrera": "Derecho", "id_materia": "Derecho Procesal Civil · PROCE"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 13, "id_materia": 71}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (417, NULL, 'CREACION', 'CRUD', 'carreras', 14, NULL, '{"id": 14, "nombre": "Ciencias Políticas", "_registro": "Ciencias Políticas", "id_facultad": 4, "_referencias": {"id_facultad": "Facultad de Ciencias Jurídicas y Políticas (FCJP)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (418, NULL, 'CREACION', 'CRUD', 'materias', 72, NULL, '{"id": 72, "sigla": "POL-TH", "nombre": "Teoría Política", "_registro": "Teoría Política · POL-TH", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 72}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (419, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Teoría Política · Ciencias Políticas", "id_carrera": 14, "id_materia": 72, "_referencias": {"id_carrera": "Ciencias Políticas", "id_materia": "Teoría Política · POL-TH"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 14, "id_materia": 72}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (420, NULL, 'CREACION', 'CRUD', 'materias', 73, NULL, '{"id": 73, "sigla": "REL-INT", "nombre": "Relaciones Internacionales", "_registro": "Relaciones Internacionales · REL-INT", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 73}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (421, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Relaciones Internacionales · Ciencias Políticas", "id_carrera": 14, "id_materia": 73, "_referencias": {"id_carrera": "Ciencias Políticas", "id_materia": "Relaciones Internacionales · REL-INT"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 14, "id_materia": 73}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (422, NULL, 'CREACION', 'CRUD', 'materias', 74, NULL, '{"id": 74, "sigla": "POL-BOL", "nombre": "Política Boliviana", "_registro": "Política Boliviana · POL-BOL", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 74}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (423, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Política Boliviana · Ciencias Políticas", "id_carrera": 14, "id_materia": 74, "_referencias": {"id_carrera": "Ciencias Políticas", "id_materia": "Política Boliviana · POL-BOL"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 14, "id_materia": 74}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (424, NULL, 'CREACION', 'CRUD', 'materias', 75, NULL, '{"id": 75, "sigla": "ADM-PUB", "nombre": "Administración Pública", "_registro": "Administración Pública · ADM-PUB", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 75}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (425, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Administración Pública · Ciencias Políticas", "id_carrera": 14, "id_materia": 75, "_referencias": {"id_carrera": "Ciencias Políticas", "id_materia": "Administración Pública · ADM-PUB"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 14, "id_materia": 75}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (426, NULL, 'CREACION', 'CRUD', 'facultades', 5, NULL, '{"id": 5, "nombre": "Facultad de Medicina (FM)", "_registro": "Facultad de Medicina (FM)", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (427, NULL, 'CREACION', 'CRUD', 'ambientes', 18, NULL, '{"id": 18, "nombre": "Aula Magna FM", "_registro": "Aula Magna FM", "capacidad": 300, "estadoAula": "DISPONIBLE", "id_facultad": 5, "id_tipoAula": 3, "_referencias": {"id_facultad": "Facultad de Medicina (FM)", "id_tipoAula": "Auditorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (428, NULL, 'CREACION', 'CRUD', 'ambientes', 19, NULL, '{"id": 19, "nombre": "Laboratorio Anatomía FM", "_registro": "Laboratorio Anatomía FM", "capacidad": 30, "estadoAula": "DISPONIBLE", "id_facultad": 5, "id_tipoAula": 2, "_referencias": {"id_facultad": "Facultad de Medicina (FM)", "id_tipoAula": "Laboratorio"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (429, NULL, 'CREACION', 'CRUD', 'ambientes', 20, NULL, '{"id": 20, "nombre": "Aula A FM", "_registro": "Aula A FM", "capacidad": 100, "estadoAula": "DISPONIBLE", "id_facultad": 5, "id_tipoAula": 1, "_referencias": {"id_facultad": "Facultad de Medicina (FM)", "id_tipoAula": "Aula"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (430, NULL, 'CREACION', 'CRUD', 'carreras', 15, NULL, '{"id": 15, "nombre": "Medicina", "_registro": "Medicina", "id_facultad": 5, "_referencias": {"id_facultad": "Facultad de Medicina (FM)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (431, NULL, 'CREACION', 'CRUD', 'materias', 76, NULL, '{"id": 76, "sigla": "ANAT", "nombre": "Anatomía Humana", "_registro": "Anatomía Humana · ANAT", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 76}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (432, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Anatomía Humana · Medicina", "id_carrera": 15, "id_materia": 76, "_referencias": {"id_carrera": "Medicina", "id_materia": "Anatomía Humana · ANAT"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 15, "id_materia": 76}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (433, NULL, 'CREACION', 'CRUD', 'materias', 77, NULL, '{"id": 77, "sigla": "FISIOL", "nombre": "Fisiología", "_registro": "Fisiología · FISIOL", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 77}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (434, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Fisiología · Medicina", "id_carrera": 15, "id_materia": 77, "_referencias": {"id_carrera": "Medicina", "id_materia": "Fisiología · FISIOL"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 15, "id_materia": 77}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (435, NULL, 'CREACION', 'CRUD', 'materias', 78, NULL, '{"id": 78, "sigla": "BIOQUIM", "nombre": "Bioquímica", "_registro": "Bioquímica · BIOQUIM", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 78}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (436, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Bioquímica · Medicina", "id_carrera": 15, "id_materia": 78, "_referencias": {"id_carrera": "Medicina", "id_materia": "Bioquímica · BIOQUIM"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 15, "id_materia": 78}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (437, NULL, 'CREACION', 'CRUD', 'materias', 79, NULL, '{"id": 79, "sigla": "PATOL", "nombre": "Patología General", "_registro": "Patología General · PATOL", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 79}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (438, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Patología General · Medicina", "id_carrera": 15, "id_materia": 79, "_referencias": {"id_carrera": "Medicina", "id_materia": "Patología General · PATOL"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 15, "id_materia": 79}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (439, NULL, 'CREACION', 'CRUD', 'materias', 80, NULL, '{"id": 80, "sigla": "FARMA", "nombre": "Farmacología", "_registro": "Farmacología · FARMA", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 80}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (440, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Farmacología · Medicina", "id_carrera": 15, "id_materia": 80, "_referencias": {"id_carrera": "Medicina", "id_materia": "Farmacología · FARMA"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 15, "id_materia": 80}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (441, NULL, 'CREACION', 'CRUD', 'materias', 81, NULL, '{"id": 81, "sigla": "MED-INT", "nombre": "Medicina Interna", "_registro": "Medicina Interna · MED-INT", "_referencias": {}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 81}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (442, NULL, 'CREACION', 'CRUD', 'carrera_materia', NULL, NULL, '{"_registro": "Medicina Interna · Medicina", "id_carrera": 15, "id_materia": 81, "_referencias": {"id_carrera": "Medicina", "id_materia": "Medicina Interna · MED-INT"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_carrera": 15, "id_materia": 81}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (443, NULL, 'CREACION', 'CRUD', 'usuarios', 3, NULL, '{"id": 3, "email": "vl.costas@umss.edu.bo", "nombre": "Vladimir", "apellido": "Costas Cuba", "telefono": null, "_registro": "Vladimir Costas Cuba · vl.costas@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (444, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Vladimir Costas Cuba", "usuario_id": 3, "_referencias": {"rol_id": "Docente", "usuario_id": "Vladimir Costas Cuba"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (445, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 1, NULL, '{"id": 1, "_registro": "Ingeniería de Sistemas · Facultad de Ciencias y Tecnología (FCyT) · Vladimir Costas Cuba", "id_carrera": 1, "id_materia": null, "id_usuario": 3, "id_facultad": 1, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_usuario": "Vladimir Costas Cuba", "id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (505, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Sebastian Vargas Orellana", "usuario_id": 22, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Sebastian Vargas Orellana"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (446, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 2, NULL, '{"id": 2, "_registro": "Ingeniería Informática · Facultad de Ciencias y Tecnología (FCyT) · Vladimir Costas Cuba", "id_carrera": 2, "id_materia": null, "id_usuario": 3, "id_facultad": 1, "_referencias": {"id_carrera": "Ingeniería Informática", "id_usuario": "Vladimir Costas Cuba", "id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (447, NULL, 'CREACION', 'CRUD', 'usuarios', 4, NULL, '{"id": 4, "email": "mi.morales@umss.edu.bo", "nombre": "Miriam", "apellido": "Morales Serrudo", "telefono": null, "_registro": "Miriam Morales Serrudo · mi.morales@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (448, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Miriam Morales Serrudo", "usuario_id": 4, "_referencias": {"rol_id": "Docente", "usuario_id": "Miriam Morales Serrudo"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (449, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 3, NULL, '{"id": 3, "_registro": "Ingeniería de Sistemas · Facultad de Ciencias y Tecnología (FCyT) · Miriam Morales Serrudo", "id_carrera": 1, "id_materia": null, "id_usuario": 4, "id_facultad": 1, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_usuario": "Miriam Morales Serrudo", "id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (450, NULL, 'CREACION', 'CRUD', 'usuarios', 5, NULL, '{"id": 5, "email": "ed.flores@umss.edu.bo", "nombre": "Edgar", "apellido": "Flores Tola", "telefono": null, "_registro": "Edgar Flores Tola · ed.flores@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (451, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Edgar Flores Tola", "usuario_id": 5, "_referencias": {"rol_id": "Docente", "usuario_id": "Edgar Flores Tola"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (452, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 4, NULL, '{"id": 4, "_registro": "Ingeniería de Sistemas · Facultad de Ciencias y Tecnología (FCyT) · Edgar Flores Tola", "id_carrera": 1, "id_materia": null, "id_usuario": 5, "id_facultad": 1, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_usuario": "Edgar Flores Tola", "id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (453, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 5, NULL, '{"id": 5, "_registro": "Ingeniería Informática · Facultad de Ciencias y Tecnología (FCyT) · Edgar Flores Tola", "id_carrera": 2, "id_materia": null, "id_usuario": 5, "id_facultad": 1, "_referencias": {"id_carrera": "Ingeniería Informática", "id_usuario": "Edgar Flores Tola", "id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (454, NULL, 'CREACION', 'CRUD', 'usuarios', 6, NULL, '{"id": 6, "email": "ro.arteaga@umss.edu.bo", "nombre": "Rosario", "apellido": "Arteaga Uzquiano", "telefono": null, "_registro": "Rosario Arteaga Uzquiano · ro.arteaga@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (455, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Rosario Arteaga Uzquiano", "usuario_id": 6, "_referencias": {"rol_id": "Docente", "usuario_id": "Rosario Arteaga Uzquiano"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (456, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 6, NULL, '{"id": 6, "_registro": "Ingeniería de Sistemas · Facultad de Ciencias y Tecnología (FCyT) · Rosario Arteaga Uzquiano", "id_carrera": 1, "id_materia": null, "id_usuario": 6, "id_facultad": 1, "_referencias": {"id_carrera": "Ingeniería de Sistemas", "id_usuario": "Rosario Arteaga Uzquiano", "id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (457, NULL, 'CREACION', 'CRUD', 'usuarios', 7, NULL, '{"id": 7, "email": "ca.penaranda@umss.edu.bo", "nombre": "Carlos", "apellido": "Peñaranda Flores", "telefono": null, "_registro": "Carlos Peñaranda Flores · ca.penaranda@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (458, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Carlos Peñaranda Flores", "usuario_id": 7, "_referencias": {"rol_id": "Docente", "usuario_id": "Carlos Peñaranda Flores"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (459, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 7, NULL, '{"id": 7, "_registro": "Ingeniería Informática · Facultad de Ciencias y Tecnología (FCyT) · Carlos Peñaranda Flores", "id_carrera": 2, "id_materia": null, "id_usuario": 7, "id_facultad": 1, "_referencias": {"id_carrera": "Ingeniería Informática", "id_usuario": "Carlos Peñaranda Flores", "id_facultad": "Facultad de Ciencias y Tecnología (FCyT)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (460, NULL, 'CREACION', 'CRUD', 'usuarios', 8, NULL, '{"id": 8, "email": "pa.burgoa@umss.edu.bo", "nombre": "Patricia", "apellido": "Burgoa Tarifa", "telefono": null, "_registro": "Patricia Burgoa Tarifa · pa.burgoa@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (461, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Patricia Burgoa Tarifa", "usuario_id": 8, "_referencias": {"rol_id": "Docente", "usuario_id": "Patricia Burgoa Tarifa"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (462, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 8, NULL, '{"id": 8, "_registro": "Administración de Empresas · Facultad de Ciencias Económicas (FCE) · Patricia Burgoa Tarifa", "id_carrera": 6, "id_materia": null, "id_usuario": 8, "id_facultad": 2, "_referencias": {"id_carrera": "Administración de Empresas", "id_usuario": "Patricia Burgoa Tarifa", "id_facultad": "Facultad de Ciencias Económicas (FCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (463, NULL, 'CREACION', 'CRUD', 'usuarios', 9, NULL, '{"id": 9, "email": "ma.quiroga@umss.edu.bo", "nombre": "Marco", "apellido": "Quiroga Villanueva", "telefono": null, "_registro": "Marco Quiroga Villanueva · ma.quiroga@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (464, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Marco Quiroga Villanueva", "usuario_id": 9, "_referencias": {"rol_id": "Docente", "usuario_id": "Marco Quiroga Villanueva"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (465, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 9, NULL, '{"id": 9, "_registro": "Contaduría Pública · Facultad de Ciencias Económicas (FCE) · Marco Quiroga Villanueva", "id_carrera": 7, "id_materia": null, "id_usuario": 9, "id_facultad": 2, "_referencias": {"id_carrera": "Contaduría Pública", "id_usuario": "Marco Quiroga Villanueva", "id_facultad": "Facultad de Ciencias Económicas (FCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (466, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 10, NULL, '{"id": 10, "_registro": "Economía · Facultad de Ciencias Económicas (FCE) · Marco Quiroga Villanueva", "id_carrera": 8, "id_materia": null, "id_usuario": 9, "id_facultad": 2, "_referencias": {"id_carrera": "Economía", "id_usuario": "Marco Quiroga Villanueva", "id_facultad": "Facultad de Ciencias Económicas (FCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (467, NULL, 'CREACION', 'CRUD', 'usuarios', 10, NULL, '{"id": 10, "email": "an.sejas@umss.edu.bo", "nombre": "Ana", "apellido": "Sejas Mendivil", "telefono": null, "_registro": "Ana Sejas Mendivil · an.sejas@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (468, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Ana Sejas Mendivil", "usuario_id": 10, "_referencias": {"rol_id": "Docente", "usuario_id": "Ana Sejas Mendivil"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (469, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 11, NULL, '{"id": 11, "_registro": "Psicología · Facultad de Humanidades y Ciencias de la Educación (FHCE) · Ana Sejas Mendivil", "id_carrera": 10, "id_materia": null, "id_usuario": 10, "id_facultad": 3, "_referencias": {"id_carrera": "Psicología", "id_usuario": "Ana Sejas Mendivil", "id_facultad": "Facultad de Humanidades y Ciencias de la Educación (FHCE)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (470, NULL, 'CREACION', 'CRUD', 'usuarios', 11, NULL, '{"id": 11, "email": "ra.zapata@umss.edu.bo", "nombre": "Ramiro", "apellido": "Zapata Arce", "telefono": null, "_registro": "Ramiro Zapata Arce · ra.zapata@umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (471, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 2, "_registro": "Docente · Ramiro Zapata Arce", "usuario_id": 11, "_referencias": {"rol_id": "Docente", "usuario_id": "Ramiro Zapata Arce"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 2, "usuario_id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (472, NULL, 'CREACION', 'CRUD', 'usuario_alcance', 12, NULL, '{"id": 12, "_registro": "Derecho · Facultad de Ciencias Jurídicas y Políticas (FCJP) · Ramiro Zapata Arce", "id_carrera": 13, "id_materia": null, "id_usuario": 11, "id_facultad": 4, "_referencias": {"id_carrera": "Derecho", "id_usuario": "Ramiro Zapata Arce", "id_facultad": "Facultad de Ciencias Jurídicas y Políticas (FCJP)"}}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (473, NULL, 'CREACION', 'CRUD', 'cargas_estudiantes', 1, NULL, '{"id": 1, "_registro": null, "cargado_por": 1, "fecha_carga": "2026-12-07T21:29:36.486", "_referencias": {"cargado_por": "Admin ExaControl"}, "cantidad_registros": 28}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (474, NULL, 'CREACION', 'CRUD', 'usuarios', 12, NULL, '{"id": 12, "email": "201901234@est.umss.edu.bo", "nombre": "Alejandro", "apellido": "Mamani Quispe", "telefono": null, "_registro": "Alejandro Mamani Quispe · 201901234@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (475, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Alejandro Mamani Quispe", "usuario_id": 12, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Alejandro Mamani Quispe"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (476, NULL, 'CREACION', 'CRUD', 'estudiantes', 1, NULL, '{"ci": "8765432", "id": 1, "nombre": "Alejandro", "cod_sis": "201901234", "apellido": "Mamani Quispe", "carga_id": 1, "telefono": null, "_registro": "Alejandro Mamani Quispe · 201901234", "qr_version": 1, "usuario_id": 12, "_referencias": {"usuario_id": "Alejandro Mamani Quispe"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (477, NULL, 'CREACION', 'CRUD', 'usuarios', 13, NULL, '{"id": 13, "email": "201901235@est.umss.edu.bo", "nombre": "Gabriela", "apellido": "Torrez Balderrama", "telefono": null, "_registro": "Gabriela Torrez Balderrama · 201901235@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (478, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Gabriela Torrez Balderrama", "usuario_id": 13, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Gabriela Torrez Balderrama"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (479, NULL, 'CREACION', 'CRUD', 'estudiantes', 2, NULL, '{"ci": "7654321", "id": 2, "nombre": "Gabriela", "cod_sis": "201901235", "apellido": "Torrez Balderrama", "carga_id": 1, "telefono": null, "_registro": "Gabriela Torrez Balderrama · 201901235", "qr_version": 1, "usuario_id": 13, "_referencias": {"usuario_id": "Gabriela Torrez Balderrama"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (480, NULL, 'CREACION', 'CRUD', 'usuarios', 14, NULL, '{"id": 14, "email": "201901236@est.umss.edu.bo", "nombre": "Diego", "apellido": "Camacho Vargas", "telefono": null, "_registro": "Diego Camacho Vargas · 201901236@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (481, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Diego Camacho Vargas", "usuario_id": 14, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Diego Camacho Vargas"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (482, NULL, 'CREACION', 'CRUD', 'estudiantes', 3, NULL, '{"ci": "6543210", "id": 3, "nombre": "Diego", "cod_sis": "201901236", "apellido": "Camacho Vargas", "carga_id": 1, "telefono": null, "_registro": "Diego Camacho Vargas · 201901236", "qr_version": 1, "usuario_id": 14, "_referencias": {"usuario_id": "Diego Camacho Vargas"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (483, NULL, 'CREACION', 'CRUD', 'usuarios', 15, NULL, '{"id": 15, "email": "201901237@est.umss.edu.bo", "nombre": "Valeria", "apellido": "Rojas Quiroga", "telefono": null, "_registro": "Valeria Rojas Quiroga · 201901237@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (485, NULL, 'CREACION', 'CRUD', 'estudiantes', 4, NULL, '{"ci": "5432109", "id": 4, "nombre": "Valeria", "cod_sis": "201901237", "apellido": "Rojas Quiroga", "carga_id": 1, "telefono": null, "_registro": "Valeria Rojas Quiroga · 201901237", "qr_version": 1, "usuario_id": 15, "_referencias": {"usuario_id": "Valeria Rojas Quiroga"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (486, NULL, 'CREACION', 'CRUD', 'usuarios', 16, NULL, '{"id": 16, "email": "201901238@est.umss.edu.bo", "nombre": "Rodrigo", "apellido": "Soto Villarroel", "telefono": null, "_registro": "Rodrigo Soto Villarroel · 201901238@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (487, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Rodrigo Soto Villarroel", "usuario_id": 16, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Rodrigo Soto Villarroel"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (488, NULL, 'CREACION', 'CRUD', 'estudiantes', 5, NULL, '{"ci": "4321098", "id": 5, "nombre": "Rodrigo", "cod_sis": "201901238", "apellido": "Soto Villarroel", "carga_id": 1, "telefono": null, "_registro": "Rodrigo Soto Villarroel · 201901238", "qr_version": 1, "usuario_id": 16, "_referencias": {"usuario_id": "Rodrigo Soto Villarroel"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (489, NULL, 'CREACION', 'CRUD', 'usuarios', 17, NULL, '{"id": 17, "email": "202001001@est.umss.edu.bo", "nombre": "Luciana", "apellido": "Pedraza Montano", "telefono": null, "_registro": "Luciana Pedraza Montano · 202001001@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (490, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Luciana Pedraza Montano", "usuario_id": 17, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Luciana Pedraza Montano"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (491, NULL, 'CREACION', 'CRUD', 'estudiantes', 6, NULL, '{"ci": "9876543", "id": 6, "nombre": "Luciana", "cod_sis": "202001001", "apellido": "Pedraza Montano", "carga_id": 1, "telefono": null, "_registro": "Luciana Pedraza Montano · 202001001", "qr_version": 1, "usuario_id": 17, "_referencias": {"usuario_id": "Luciana Pedraza Montano"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (492, NULL, 'CREACION', 'CRUD', 'usuarios', 18, NULL, '{"id": 18, "email": "202001002@est.umss.edu.bo", "nombre": "Fernando", "apellido": "Aguilar Rivas", "telefono": null, "_registro": "Fernando Aguilar Rivas · 202001002@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (493, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Fernando Aguilar Rivas", "usuario_id": 18, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Fernando Aguilar Rivas"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (494, NULL, 'CREACION', 'CRUD', 'estudiantes', 7, NULL, '{"ci": "8765430", "id": 7, "nombre": "Fernando", "cod_sis": "202001002", "apellido": "Aguilar Rivas", "carga_id": 1, "telefono": null, "_registro": "Fernando Aguilar Rivas · 202001002", "qr_version": 1, "usuario_id": 18, "_referencias": {"usuario_id": "Fernando Aguilar Rivas"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (495, NULL, 'CREACION', 'CRUD', 'usuarios', 19, NULL, '{"id": 19, "email": "202001003@est.umss.edu.bo", "nombre": "Daniela", "apellido": "Cruz Herrera", "telefono": null, "_registro": "Daniela Cruz Herrera · 202001003@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (496, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Daniela Cruz Herrera", "usuario_id": 19, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Daniela Cruz Herrera"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (497, NULL, 'CREACION', 'CRUD', 'estudiantes', 8, NULL, '{"ci": "7654328", "id": 8, "nombre": "Daniela", "cod_sis": "202001003", "apellido": "Cruz Herrera", "carga_id": 1, "telefono": null, "_registro": "Daniela Cruz Herrera · 202001003", "qr_version": 1, "usuario_id": 19, "_referencias": {"usuario_id": "Daniela Cruz Herrera"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (498, NULL, 'CREACION', 'CRUD', 'usuarios', 20, NULL, '{"id": 20, "email": "202001004@est.umss.edu.bo", "nombre": "Andres", "apellido": "Lima Bernal", "telefono": null, "_registro": "Andres Lima Bernal · 202001004@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (499, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Andres Lima Bernal", "usuario_id": 20, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Andres Lima Bernal"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (500, NULL, 'CREACION', 'CRUD', 'estudiantes', 9, NULL, '{"ci": "6543217", "id": 9, "nombre": "Andres", "cod_sis": "202001004", "apellido": "Lima Bernal", "carga_id": 1, "telefono": null, "_registro": "Andres Lima Bernal · 202001004", "qr_version": 1, "usuario_id": 20, "_referencias": {"usuario_id": "Andres Lima Bernal"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (501, NULL, 'CREACION', 'CRUD', 'usuarios', 21, NULL, '{"id": 21, "email": "202001005@est.umss.edu.bo", "nombre": "Camila", "apellido": "Flores Gutierrez", "telefono": null, "_registro": "Camila Flores Gutierrez · 202001005@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (502, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Camila Flores Gutierrez", "usuario_id": 21, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Camila Flores Gutierrez"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (503, NULL, 'CREACION', 'CRUD', 'estudiantes', 10, NULL, '{"ci": "5432106", "id": 10, "nombre": "Camila", "cod_sis": "202001005", "apellido": "Flores Gutierrez", "carga_id": 1, "telefono": null, "_registro": "Camila Flores Gutierrez · 202001005", "qr_version": 1, "usuario_id": 21, "_referencias": {"usuario_id": "Camila Flores Gutierrez"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (504, NULL, 'CREACION', 'CRUD', 'usuarios', 22, NULL, '{"id": 22, "email": "202101010@est.umss.edu.bo", "nombre": "Sebastian", "apellido": "Vargas Orellana", "telefono": null, "_registro": "Sebastian Vargas Orellana · 202101010@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (506, NULL, 'CREACION', 'CRUD', 'estudiantes', 11, NULL, '{"ci": "4321095", "id": 11, "nombre": "Sebastian", "cod_sis": "202101010", "apellido": "Vargas Orellana", "carga_id": 1, "telefono": null, "_registro": "Sebastian Vargas Orellana · 202101010", "qr_version": 1, "usuario_id": 22, "_referencias": {"usuario_id": "Sebastian Vargas Orellana"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (507, NULL, 'CREACION', 'CRUD', 'usuarios', 23, NULL, '{"id": 23, "email": "202101011@est.umss.edu.bo", "nombre": "Natalia", "apellido": "Quispe Calle", "telefono": null, "_registro": "Natalia Quispe Calle · 202101011@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (508, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Natalia Quispe Calle", "usuario_id": 23, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Natalia Quispe Calle"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (509, NULL, 'CREACION', 'CRUD', 'estudiantes', 12, NULL, '{"ci": "3210984", "id": 12, "nombre": "Natalia", "cod_sis": "202101011", "apellido": "Quispe Calle", "carga_id": 1, "telefono": null, "_registro": "Natalia Quispe Calle · 202101011", "qr_version": 1, "usuario_id": 23, "_referencias": {"usuario_id": "Natalia Quispe Calle"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (510, NULL, 'CREACION', 'CRUD', 'usuarios', 24, NULL, '{"id": 24, "email": "202101012@est.umss.edu.bo", "nombre": "Josue", "apellido": "Medina Salinas", "telefono": null, "_registro": "Josue Medina Salinas · 202101012@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (511, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Josue Medina Salinas", "usuario_id": 24, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Josue Medina Salinas"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (512, NULL, 'CREACION', 'CRUD', 'estudiantes', 13, NULL, '{"ci": "2109873", "id": 13, "nombre": "Josue", "cod_sis": "202101012", "apellido": "Medina Salinas", "carga_id": 1, "telefono": null, "_registro": "Josue Medina Salinas · 202101012", "qr_version": 1, "usuario_id": 24, "_referencias": {"usuario_id": "Josue Medina Salinas"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (513, NULL, 'CREACION', 'CRUD', 'usuarios', 25, NULL, '{"id": 25, "email": "202101013@est.umss.edu.bo", "nombre": "Andrea", "apellido": "Heredia Ponce", "telefono": null, "_registro": "Andrea Heredia Ponce · 202101013@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (514, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Andrea Heredia Ponce", "usuario_id": 25, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Andrea Heredia Ponce"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (515, NULL, 'CREACION', 'CRUD', 'estudiantes', 14, NULL, '{"ci": "1098762", "id": 14, "nombre": "Andrea", "cod_sis": "202101013", "apellido": "Heredia Ponce", "carga_id": 1, "telefono": null, "_registro": "Andrea Heredia Ponce · 202101013", "qr_version": 1, "usuario_id": 25, "_referencias": {"usuario_id": "Andrea Heredia Ponce"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (516, NULL, 'CREACION', 'CRUD', 'usuarios', 26, NULL, '{"id": 26, "email": "202101014@est.umss.edu.bo", "nombre": "Pablo", "apellido": "Gutierrez Chavez", "telefono": null, "_registro": "Pablo Gutierrez Chavez · 202101014@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (517, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Pablo Gutierrez Chavez", "usuario_id": 26, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Pablo Gutierrez Chavez"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (518, NULL, 'CREACION', 'CRUD', 'estudiantes', 15, NULL, '{"ci": "9988776", "id": 15, "nombre": "Pablo", "cod_sis": "202101014", "apellido": "Gutierrez Chavez", "carga_id": 1, "telefono": null, "_registro": "Pablo Gutierrez Chavez · 202101014", "qr_version": 1, "usuario_id": 26, "_referencias": {"usuario_id": "Pablo Gutierrez Chavez"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (519, NULL, 'CREACION', 'CRUD', 'usuarios', 27, NULL, '{"id": 27, "email": "202001050@est.umss.edu.bo", "nombre": "Javier", "apellido": "Mendoza Teran", "telefono": null, "_registro": "Javier Mendoza Teran · 202001050@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (520, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Javier Mendoza Teran", "usuario_id": 27, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Javier Mendoza Teran"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (521, NULL, 'CREACION', 'CRUD', 'estudiantes', 16, NULL, '{"ci": "8877665", "id": 16, "nombre": "Javier", "cod_sis": "202001050", "apellido": "Mendoza Teran", "carga_id": 1, "telefono": null, "_registro": "Javier Mendoza Teran · 202001050", "qr_version": 1, "usuario_id": 27, "_referencias": {"usuario_id": "Javier Mendoza Teran"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (522, NULL, 'CREACION', 'CRUD', 'usuarios', 28, NULL, '{"id": 28, "email": "202001051@est.umss.edu.bo", "nombre": "Sofia", "apellido": "Alvarado Coca", "telefono": null, "_registro": "Sofia Alvarado Coca · 202001051@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (523, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Sofia Alvarado Coca", "usuario_id": 28, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Sofia Alvarado Coca"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (524, NULL, 'CREACION', 'CRUD', 'estudiantes', 17, NULL, '{"ci": "7766554", "id": 17, "nombre": "Sofia", "cod_sis": "202001051", "apellido": "Alvarado Coca", "carga_id": 1, "telefono": null, "_registro": "Sofia Alvarado Coca · 202001051", "qr_version": 1, "usuario_id": 28, "_referencias": {"usuario_id": "Sofia Alvarado Coca"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (525, NULL, 'CREACION', 'CRUD', 'usuarios', 29, NULL, '{"id": 29, "email": "202001052@est.umss.edu.bo", "nombre": "Miguel", "apellido": "Vasquez Fuentes", "telefono": null, "_registro": "Miguel Vasquez Fuentes · 202001052@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 29}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (526, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Miguel Vasquez Fuentes", "usuario_id": 29, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Miguel Vasquez Fuentes"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 29}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (527, NULL, 'CREACION', 'CRUD', 'estudiantes', 18, NULL, '{"ci": "6655443", "id": 18, "nombre": "Miguel", "cod_sis": "202001052", "apellido": "Vasquez Fuentes", "carga_id": 1, "telefono": null, "_registro": "Miguel Vasquez Fuentes · 202001052", "qr_version": 1, "usuario_id": 29, "_referencias": {"usuario_id": "Miguel Vasquez Fuentes"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (528, NULL, 'CREACION', 'CRUD', 'usuarios', 30, NULL, '{"id": 30, "email": "202001053@est.umss.edu.bo", "nombre": "Isabella", "apellido": "Pardo Daza", "telefono": null, "_registro": "Isabella Pardo Daza · 202001053@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 30}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (529, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Isabella Pardo Daza", "usuario_id": 30, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Isabella Pardo Daza"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 30}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (530, NULL, 'CREACION', 'CRUD', 'estudiantes', 19, NULL, '{"ci": "5544332", "id": 19, "nombre": "Isabella", "cod_sis": "202001053", "apellido": "Pardo Daza", "carga_id": 1, "telefono": null, "_registro": "Isabella Pardo Daza · 202001053", "qr_version": 1, "usuario_id": 30, "_referencias": {"usuario_id": "Isabella Pardo Daza"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (531, NULL, 'CREACION', 'CRUD', 'usuarios', 31, NULL, '{"id": 31, "email": "202001054@est.umss.edu.bo", "nombre": "Emilio", "apellido": "Romero Bejarano", "telefono": null, "_registro": "Emilio Romero Bejarano · 202001054@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 31}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (532, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Emilio Romero Bejarano", "usuario_id": 31, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Emilio Romero Bejarano"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 31}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (533, NULL, 'CREACION', 'CRUD', 'estudiantes', 20, NULL, '{"ci": "4433221", "id": 20, "nombre": "Emilio", "cod_sis": "202001054", "apellido": "Romero Bejarano", "carga_id": 1, "telefono": null, "_registro": "Emilio Romero Bejarano · 202001054", "qr_version": 1, "usuario_id": 31, "_referencias": {"usuario_id": "Emilio Romero Bejarano"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (534, NULL, 'CREACION', 'CRUD', 'usuarios', 32, NULL, '{"id": 32, "email": "202000100@est.umss.edu.bo", "nombre": "Valentina", "apellido": "Sandoval Rada", "telefono": null, "_registro": "Valentina Sandoval Rada · 202000100@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 32}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (535, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Valentina Sandoval Rada", "usuario_id": 32, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Valentina Sandoval Rada"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 32}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (536, NULL, 'CREACION', 'CRUD', 'estudiantes', 21, NULL, '{"ci": "3322110", "id": 21, "nombre": "Valentina", "cod_sis": "202000100", "apellido": "Sandoval Rada", "carga_id": 1, "telefono": null, "_registro": "Valentina Sandoval Rada · 202000100", "qr_version": 1, "usuario_id": 32, "_referencias": {"usuario_id": "Valentina Sandoval Rada"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (537, NULL, 'CREACION', 'CRUD', 'usuarios', 33, NULL, '{"id": 33, "email": "202000101@est.umss.edu.bo", "nombre": "Nicolas", "apellido": "Vega Mostacedo", "telefono": null, "_registro": "Nicolas Vega Mostacedo · 202000101@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 33}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (538, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Nicolas Vega Mostacedo", "usuario_id": 33, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Nicolas Vega Mostacedo"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 33}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (539, NULL, 'CREACION', 'CRUD', 'estudiantes', 22, NULL, '{"ci": "2211009", "id": 22, "nombre": "Nicolas", "cod_sis": "202000101", "apellido": "Vega Mostacedo", "carga_id": 1, "telefono": null, "_registro": "Nicolas Vega Mostacedo · 202000101", "qr_version": 1, "usuario_id": 33, "_referencias": {"usuario_id": "Nicolas Vega Mostacedo"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (540, NULL, 'CREACION', 'CRUD', 'usuarios', 34, NULL, '{"id": 34, "email": "202000102@est.umss.edu.bo", "nombre": "Mariana", "apellido": "Ibanez Cortez", "telefono": null, "_registro": "Mariana Ibanez Cortez · 202000102@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 34}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (541, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Mariana Ibanez Cortez", "usuario_id": 34, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Mariana Ibanez Cortez"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 34}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (542, NULL, 'CREACION', 'CRUD', 'estudiantes', 23, NULL, '{"ci": "1100998", "id": 23, "nombre": "Mariana", "cod_sis": "202000102", "apellido": "Ibanez Cortez", "carga_id": 1, "telefono": null, "_registro": "Mariana Ibanez Cortez · 202000102", "qr_version": 1, "usuario_id": 34, "_referencias": {"usuario_id": "Mariana Ibanez Cortez"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (543, NULL, 'CREACION', 'CRUD', 'usuarios', 35, NULL, '{"id": 35, "email": "202000103@est.umss.edu.bo", "nombre": "Claudio", "apellido": "Ramos Antelo", "telefono": null, "_registro": "Claudio Ramos Antelo · 202000103@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 35}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (544, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Claudio Ramos Antelo", "usuario_id": 35, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Claudio Ramos Antelo"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 35}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (545, NULL, 'CREACION', 'CRUD', 'estudiantes', 24, NULL, '{"ci": "9900887", "id": 24, "nombre": "Claudio", "cod_sis": "202000103", "apellido": "Ramos Antelo", "carga_id": 1, "telefono": null, "_registro": "Claudio Ramos Antelo · 202000103", "qr_version": 1, "usuario_id": 35, "_referencias": {"usuario_id": "Claudio Ramos Antelo"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (546, NULL, 'CREACION', 'CRUD', 'usuarios', 36, NULL, '{"id": 36, "email": "202000104@est.umss.edu.bo", "nombre": "Paulina", "apellido": "Cespedes Arana", "telefono": null, "_registro": "Paulina Cespedes Arana · 202000104@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 36}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (547, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Paulina Cespedes Arana", "usuario_id": 36, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Paulina Cespedes Arana"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 36}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (548, NULL, 'CREACION', 'CRUD', 'estudiantes', 25, NULL, '{"ci": "8800776", "id": 25, "nombre": "Paulina", "cod_sis": "202000104", "apellido": "Cespedes Arana", "carga_id": 1, "telefono": null, "_registro": "Paulina Cespedes Arana · 202000104", "qr_version": 1, "usuario_id": 36, "_referencias": {"usuario_id": "Paulina Cespedes Arana"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (549, NULL, 'CREACION', 'CRUD', 'usuarios', 37, NULL, '{"id": 37, "email": "202100200@est.umss.edu.bo", "nombre": "Elena", "apellido": "Morales Vargas", "telefono": null, "_registro": "Elena Morales Vargas · 202100200@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (550, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Elena Morales Vargas", "usuario_id": 37, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Elena Morales Vargas"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 37}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (551, NULL, 'CREACION', 'CRUD', 'estudiantes', 26, NULL, '{"ci": "7700665", "id": 26, "nombre": "Elena", "cod_sis": "202100200", "apellido": "Morales Vargas", "carga_id": 1, "telefono": null, "_registro": "Elena Morales Vargas · 202100200", "qr_version": 1, "usuario_id": 37, "_referencias": {"usuario_id": "Elena Morales Vargas"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (552, NULL, 'CREACION', 'CRUD', 'usuarios', 38, NULL, '{"id": 38, "email": "202100201@est.umss.edu.bo", "nombre": "Marcos", "apellido": "Ortiz Villalobos", "telefono": null, "_registro": "Marcos Ortiz Villalobos · 202100201@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (553, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Marcos Ortiz Villalobos", "usuario_id": 38, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Marcos Ortiz Villalobos"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 38}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (554, NULL, 'CREACION', 'CRUD', 'estudiantes', 27, NULL, '{"ci": "6600554", "id": 27, "nombre": "Marcos", "cod_sis": "202100201", "apellido": "Ortiz Villalobos", "carga_id": 1, "telefono": null, "_registro": "Marcos Ortiz Villalobos · 202100201", "qr_version": 1, "usuario_id": 38, "_referencias": {"usuario_id": "Marcos Ortiz Villalobos"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (555, NULL, 'CREACION', 'CRUD', 'usuarios', 39, NULL, '{"id": 39, "email": "202100202@est.umss.edu.bo", "nombre": "Cindy", "apellido": "Cabrera Soliz", "telefono": null, "_registro": "Cindy Cabrera Soliz · 202100202@est.umss.edu.bo", "deleted_at": null, "_referencias": {}, "debe_configurar_perfil": true}', NULL, '2026-12-07 17:29:34.772808', '{"id": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (556, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 5, "_registro": "Estudiante · Cindy Cabrera Soliz", "usuario_id": 39, "_referencias": {"rol_id": "Estudiante", "usuario_id": "Cindy Cabrera Soliz"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 5, "usuario_id": 39}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (557, NULL, 'CREACION', 'CRUD', 'estudiantes', 28, NULL, '{"ci": "5500443", "id": 28, "nombre": "Cindy", "cod_sis": "202100202", "apellido": "Cabrera Soliz", "carga_id": 1, "telefono": null, "_registro": "Cindy Cabrera Soliz · 202100202", "qr_version": 1, "usuario_id": 39, "_referencias": {"usuario_id": "Cindy Cabrera Soliz"}, "perfil_completo": false}', NULL, '2026-12-07 17:29:34.772808', '{"id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (558, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 1, NULL, '{"id": 1, "fecha": "2026-12-08", "estado": "RESERVADO", "_registro": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-08", "docente_id": 3, "ambiente_id": 1, "_referencias": {"docente_id": "Vladimir Costas Cuba", "ambiente_id": "Laboratorio Informática 1 (FCyT)", "horario_fijo_id": "Periodo 2"}, "horario_fijo_id": 2}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (559, NULL, 'CREACION', 'CRUD', 'examen_carrera_materia', NULL, NULL, '{"_registro": "Bases de Datos I · Ingeniería de Sistemas · Examen #1", "id_examen": 1, "id_carrera": 1, "id_materia": 2, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_carrera": "Ingeniería de Sistemas", "id_materia": "Bases de Datos I · BD1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_carrera": 1, "id_materia": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (560, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Alejandro Mamani Quispe · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Alejandro Mamani Quispe"}, "id_estudiante": 1, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (561, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Gabriela Torrez Balderrama · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Gabriela Torrez Balderrama"}, "id_estudiante": 2, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (562, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Diego Camacho Vargas · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Diego Camacho Vargas"}, "id_estudiante": 3, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (563, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Valeria Rojas Quiroga · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Valeria Rojas Quiroga"}, "id_estudiante": 4, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (564, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Rodrigo Soto Villarroel · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Rodrigo Soto Villarroel"}, "id_estudiante": 5, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (565, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Luciana Pedraza Montano · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Luciana Pedraza Montano"}, "id_estudiante": 6, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (566, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Fernando Aguilar Rivas · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Fernando Aguilar Rivas"}, "id_estudiante": 7, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (567, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Daniela Cruz Herrera · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Daniela Cruz Herrera"}, "id_estudiante": 8, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (568, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Andres Lima Bernal · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Andres Lima Bernal"}, "id_estudiante": 9, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (569, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Camila Flores Gutierrez · Examen #1", "id_examen": 1, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Camila Flores Gutierrez"}, "id_estudiante": 10, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 1, "id_estudiante": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (570, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 2, NULL, '{"id": 2, "fecha": "2026-12-08", "estado": "RESERVADO", "_registro": "Reserva: Aula A-101 (FCyT) · 2026-12-08", "docente_id": 4, "ambiente_id": 3, "_referencias": {"docente_id": "Miriam Morales Serrudo", "ambiente_id": "Aula A-101 (FCyT)", "horario_fijo_id": "Periodo 3"}, "horario_fijo_id": 3}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (571, NULL, 'CREACION', 'CRUD', 'examen_carrera_materia', NULL, NULL, '{"_registro": "Ingeniería de Software I · Ingeniería de Sistemas · Examen #2", "id_examen": 2, "id_carrera": 1, "id_materia": 4, "_referencias": {"id_examen": "Examen: Ingeniería de Software I · Segundo parcial · Aula A-101 (FCyT)", "id_carrera": "Ingeniería de Sistemas", "id_materia": "Ingeniería de Software I · ISW1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 2, "id_carrera": 1, "id_materia": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (572, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Luciana Pedraza Montano · Examen #2", "id_examen": 2, "_referencias": {"id_examen": "Examen: Ingeniería de Software I · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Luciana Pedraza Montano"}, "id_estudiante": 6, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 2, "id_estudiante": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (573, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Fernando Aguilar Rivas · Examen #2", "id_examen": 2, "_referencias": {"id_examen": "Examen: Ingeniería de Software I · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Fernando Aguilar Rivas"}, "id_estudiante": 7, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 2, "id_estudiante": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (574, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Daniela Cruz Herrera · Examen #2", "id_examen": 2, "_referencias": {"id_examen": "Examen: Ingeniería de Software I · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Daniela Cruz Herrera"}, "id_estudiante": 8, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 2, "id_estudiante": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (575, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Sebastian Vargas Orellana · Examen #2", "id_examen": 2, "_referencias": {"id_examen": "Examen: Ingeniería de Software I · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Sebastian Vargas Orellana"}, "id_estudiante": 11, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 2, "id_estudiante": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (576, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Natalia Quispe Calle · Examen #2", "id_examen": 2, "_referencias": {"id_examen": "Examen: Ingeniería de Software I · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Natalia Quispe Calle"}, "id_estudiante": 12, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 2, "id_estudiante": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (577, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Josue Medina Salinas · Examen #2", "id_examen": 2, "_referencias": {"id_examen": "Examen: Ingeniería de Software I · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Josue Medina Salinas"}, "id_estudiante": 13, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 2, "id_estudiante": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (578, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 3, NULL, '{"id": 3, "fecha": "2026-12-09", "estado": "RESERVADO", "_registro": "Reserva: Laboratorio Informática 2 (FCyT) · 2026-12-09", "docente_id": 5, "ambiente_id": 2, "_referencias": {"docente_id": "Edgar Flores Tola", "ambiente_id": "Laboratorio Informática 2 (FCyT)", "horario_fijo_id": "Periodo 6"}, "horario_fijo_id": 6}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (579, NULL, 'CREACION', 'CRUD', 'examen_carrera_materia', NULL, NULL, '{"_registro": "Redes de Computadoras · Ingeniería de Sistemas · Examen #3", "id_examen": 3, "id_carrera": 1, "id_materia": 7, "_referencias": {"id_examen": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "id_carrera": "Ingeniería de Sistemas", "id_materia": "Redes de Computadoras · REDES"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 3, "id_carrera": 1, "id_materia": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (580, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Luciana Pedraza Montano · Examen #3", "id_examen": 3, "_referencias": {"id_examen": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "id_estudiante": "Luciana Pedraza Montano"}, "id_estudiante": 6, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 3, "id_estudiante": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (581, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Fernando Aguilar Rivas · Examen #3", "id_examen": 3, "_referencias": {"id_examen": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "id_estudiante": "Fernando Aguilar Rivas"}, "id_estudiante": 7, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 3, "id_estudiante": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (582, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Daniela Cruz Herrera · Examen #3", "id_examen": 3, "_referencias": {"id_examen": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "id_estudiante": "Daniela Cruz Herrera"}, "id_estudiante": 8, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 3, "id_estudiante": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (583, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Andrea Heredia Ponce · Examen #3", "id_examen": 3, "_referencias": {"id_examen": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "id_estudiante": "Andrea Heredia Ponce"}, "id_estudiante": 14, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 3, "id_estudiante": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (584, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Pablo Gutierrez Chavez · Examen #3", "id_examen": 3, "_referencias": {"id_examen": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "id_estudiante": "Pablo Gutierrez Chavez"}, "id_estudiante": 15, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 3, "id_estudiante": 15}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (585, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 4, NULL, '{"id": 4, "fecha": "2026-12-04", "estado": "FINALIZADO", "_registro": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-04", "docente_id": 3, "ambiente_id": 1, "_referencias": {"docente_id": "Vladimir Costas Cuba", "ambiente_id": "Laboratorio Informática 1 (FCyT)", "horario_fijo_id": "Periodo 8"}, "horario_fijo_id": 8}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (586, NULL, 'CREACION', 'CRUD', 'examen_carrera_materia', NULL, NULL, '{"_registro": "Algoritmos y Programación · Ingeniería de Sistemas · Examen #4", "id_examen": 4, "id_carrera": 1, "id_materia": 1, "_referencias": {"id_examen": "Examen: Algoritmos y Programación · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_carrera": "Ingeniería de Sistemas", "id_materia": "Algoritmos y Programación · ALG"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 4, "id_carrera": 1, "id_materia": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (587, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Alejandro Mamani Quispe · Examen #4", "id_examen": 4, "_referencias": {"id_examen": "Examen: Algoritmos y Programación · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Alejandro Mamani Quispe"}, "id_estudiante": 1, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 4, "id_estudiante": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (588, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Gabriela Torrez Balderrama · Examen #4", "id_examen": 4, "_referencias": {"id_examen": "Examen: Algoritmos y Programación · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Gabriela Torrez Balderrama"}, "id_estudiante": 2, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 4, "id_estudiante": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (589, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Diego Camacho Vargas · Examen #4", "id_examen": 4, "_referencias": {"id_examen": "Examen: Algoritmos y Programación · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Diego Camacho Vargas"}, "id_estudiante": 3, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 4, "id_estudiante": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (590, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Valeria Rojas Quiroga · Examen #4", "id_examen": 4, "_referencias": {"id_examen": "Examen: Algoritmos y Programación · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Valeria Rojas Quiroga"}, "id_estudiante": 4, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 4, "id_estudiante": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (591, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Rodrigo Soto Villarroel · Examen #4", "id_examen": 4, "_referencias": {"id_examen": "Examen: Algoritmos y Programación · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Rodrigo Soto Villarroel"}, "id_estudiante": 5, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 4, "id_estudiante": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (592, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 5, NULL, '{"id": 5, "fecha": "2026-12-10", "estado": "RESERVADO", "_registro": "Reserva: Aula A-101 (FCyT) · 2026-12-10", "docente_id": 4, "ambiente_id": 3, "_referencias": {"docente_id": "Miriam Morales Serrudo", "ambiente_id": "Aula A-101 (FCyT)", "horario_fijo_id": "Periodo 1"}, "horario_fijo_id": 1}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (593, NULL, 'CREACION', 'CRUD', 'examen_carrera_materia', NULL, NULL, '{"_registro": "Ingeniería de Software II · Ingeniería de Sistemas · Examen #5", "id_examen": 5, "id_carrera": 1, "id_materia": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_carrera": "Ingeniería de Sistemas", "id_materia": "Ingeniería de Software II · ISW2"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_carrera": 1, "id_materia": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (594, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Luciana Pedraza Montano · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Luciana Pedraza Montano"}, "id_estudiante": 6, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (595, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Fernando Aguilar Rivas · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Fernando Aguilar Rivas"}, "id_estudiante": 7, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (596, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Sebastian Vargas Orellana · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Sebastian Vargas Orellana"}, "id_estudiante": 11, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (597, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Natalia Quispe Calle · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Natalia Quispe Calle"}, "id_estudiante": 12, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (598, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Josue Medina Salinas · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Josue Medina Salinas"}, "id_estudiante": 13, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (599, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Andrea Heredia Ponce · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Andrea Heredia Ponce"}, "id_estudiante": 14, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 14}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (600, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Javier Mendoza Teran · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Javier Mendoza Teran"}, "id_estudiante": 16, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 16}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (601, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Sofia Alvarado Coca · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Sofia Alvarado Coca"}, "id_estudiante": 17, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (602, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Miguel Vasquez Fuentes · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Miguel Vasquez Fuentes"}, "id_estudiante": 18, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (603, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Isabella Pardo Daza · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Isabella Pardo Daza"}, "id_estudiante": 19, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 19}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (604, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Emilio Romero Bejarano · Examen #5", "id_examen": 5, "_referencias": {"id_examen": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "id_estudiante": "Emilio Romero Bejarano"}, "id_estudiante": 20, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 5, "id_estudiante": 20}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (605, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 6, NULL, '{"id": 6, "fecha": "2026-12-11", "estado": "RESERVADO", "_registro": "Reserva: Aula 101 (FCE) · 2026-12-11", "docente_id": 6, "ambiente_id": 8, "_referencias": {"docente_id": "Rosario Arteaga Uzquiano", "ambiente_id": "Aula 101 (FCE)", "horario_fijo_id": "Periodo 4"}, "horario_fijo_id": 4}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (606, NULL, 'CREACION', 'CRUD', 'examen_carrera_materia', NULL, NULL, '{"_registro": "Administración I · Administración de Empresas · Examen #6", "id_examen": 6, "id_carrera": 6, "id_materia": 35, "_referencias": {"id_examen": "Examen: Administración I · Primer parcial · Aula 101 (FCE)", "id_carrera": "Administración de Empresas", "id_materia": "Administración I · ADM1"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 6, "id_carrera": 6, "id_materia": 35}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (607, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Valentina Sandoval Rada · Examen #6", "id_examen": 6, "_referencias": {"id_examen": "Examen: Administración I · Primer parcial · Aula 101 (FCE)", "id_estudiante": "Valentina Sandoval Rada"}, "id_estudiante": 21, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 6, "id_estudiante": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (608, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Nicolas Vega Mostacedo · Examen #6", "id_examen": 6, "_referencias": {"id_examen": "Examen: Administración I · Primer parcial · Aula 101 (FCE)", "id_estudiante": "Nicolas Vega Mostacedo"}, "id_estudiante": 22, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 6, "id_estudiante": 22}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (609, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Mariana Ibanez Cortez · Examen #6", "id_examen": 6, "_referencias": {"id_examen": "Examen: Administración I · Primer parcial · Aula 101 (FCE)", "id_estudiante": "Mariana Ibanez Cortez"}, "id_estudiante": 23, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 6, "id_estudiante": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (610, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Claudio Ramos Antelo · Examen #6", "id_examen": 6, "_referencias": {"id_examen": "Examen: Administración I · Primer parcial · Aula 101 (FCE)", "id_estudiante": "Claudio Ramos Antelo"}, "id_estudiante": 24, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 6, "id_estudiante": 24}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (611, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Paulina Cespedes Arana · Examen #6", "id_examen": 6, "_referencias": {"id_examen": "Examen: Administración I · Primer parcial · Aula 101 (FCE)", "id_estudiante": "Paulina Cespedes Arana"}, "id_estudiante": 25, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 6, "id_estudiante": 25}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (612, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 7, NULL, '{"id": 7, "fecha": "2026-12-12", "estado": "RESERVADO", "_registro": "Reserva: Aula 201 (FHCE) · 2026-12-12", "docente_id": 8, "ambiente_id": 12, "_referencias": {"docente_id": "Patricia Burgoa Tarifa", "ambiente_id": "Aula 201 (FHCE)", "horario_fijo_id": "Periodo 5"}, "horario_fijo_id": 5}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (613, NULL, 'CREACION', 'CRUD', 'examen_carrera_materia', NULL, NULL, '{"_registro": "Psicología General · Psicología · Examen #7", "id_examen": 7, "id_carrera": 10, "id_materia": 52, "_referencias": {"id_examen": "Examen: Psicología General · Segundo parcial · Aula 201 (FHCE)", "id_carrera": "Psicología", "id_materia": "Psicología General · PSI-GEN"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 7, "id_carrera": 10, "id_materia": 52}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (614, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Elena Morales Vargas · Examen #7", "id_examen": 7, "_referencias": {"id_examen": "Examen: Psicología General · Segundo parcial · Aula 201 (FHCE)", "id_estudiante": "Elena Morales Vargas"}, "id_estudiante": 26, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 7, "id_estudiante": 26}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (615, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Marcos Ortiz Villalobos · Examen #7", "id_examen": 7, "_referencias": {"id_examen": "Examen: Psicología General · Segundo parcial · Aula 201 (FHCE)", "id_estudiante": "Marcos Ortiz Villalobos"}, "id_estudiante": 27, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 7, "id_estudiante": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (616, NULL, 'CREACION', 'CRUD', 'examen_estudiante', NULL, NULL, '{"_registro": "Cindy Cabrera Soliz · Examen #7", "id_examen": 7, "_referencias": {"id_examen": "Examen: Psicología General · Segundo parcial · Aula 201 (FHCE)", "id_estudiante": "Cindy Cabrera Soliz"}, "id_estudiante": 28, "estado_habilitado": true, "motivo_inhabilitacion": null}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 7, "id_estudiante": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (617, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 8, NULL, '{"id": 8, "fecha": "2026-12-06", "estado": "CANCELADO", "_registro": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-06", "docente_id": 3, "ambiente_id": 1, "_referencias": {"docente_id": "Vladimir Costas Cuba", "ambiente_id": "Laboratorio Informática 1 (FCyT)", "horario_fijo_id": "Periodo 2"}, "horario_fijo_id": 2}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (618, NULL, 'CREACION', 'CRUD', 'examen_carrera_materia', NULL, NULL, '{"_registro": "Algoritmos y Programación · Ingeniería de Sistemas · Examen #8", "id_examen": 8, "id_carrera": 1, "id_materia": 1, "_referencias": {"id_examen": "Examen: Algoritmos y Programación · Recuperatorio · Laboratorio Informática 1 (FCyT)", "id_carrera": "Ingeniería de Sistemas", "id_materia": "Algoritmos y Programación · ALG"}}', NULL, '2026-12-07 17:29:34.772808', '{"id_examen": 8, "id_carrera": 1, "id_materia": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (619, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 9, NULL, '{"id": 9, "fecha": "2026-12-11", "estado": "RESERVADO", "_registro": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-11", "docente_id": 3, "ambiente_id": 1, "_referencias": {"docente_id": "Vladimir Costas Cuba", "ambiente_id": "Laboratorio Informática 1 (FCyT)", "horario_fijo_id": "Periodo 3"}, "horario_fijo_id": 3}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (620, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 10, NULL, '{"id": 10, "fecha": "2026-12-12", "estado": "RESERVADO", "_registro": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-12", "docente_id": 3, "ambiente_id": 1, "_referencias": {"docente_id": "Vladimir Costas Cuba", "ambiente_id": "Laboratorio Informática 1 (FCyT)", "horario_fijo_id": "Periodo 3"}, "horario_fijo_id": 3}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (621, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 11, NULL, '{"id": 11, "fecha": "2026-12-14", "estado": "RESERVADO", "_registro": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-14", "docente_id": 3, "ambiente_id": 1, "_referencias": {"docente_id": "Vladimir Costas Cuba", "ambiente_id": "Laboratorio Informática 1 (FCyT)", "horario_fijo_id": "Periodo 3"}, "horario_fijo_id": 3}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (622, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 12, NULL, '{"id": 12, "fecha": "2026-12-17", "estado": "RESERVADO", "_registro": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-17", "docente_id": 3, "ambiente_id": 1, "_referencias": {"docente_id": "Vladimir Costas Cuba", "ambiente_id": "Laboratorio Informática 1 (FCyT)", "horario_fijo_id": "Periodo 3"}, "horario_fijo_id": 3}', NULL, '2026-12-07 17:29:34.772808', '{"id": 12}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (623, NULL, 'CREACION', 'CRUD', 'reserva_ambiente', 13, NULL, '{"id": 13, "fecha": "2026-12-21", "estado": "RESERVADO", "_registro": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-21", "docente_id": 3, "ambiente_id": 1, "_referencias": {"docente_id": "Vladimir Costas Cuba", "ambiente_id": "Laboratorio Informática 1 (FCyT)", "horario_fijo_id": "Periodo 3"}, "horario_fijo_id": 3}', NULL, '2026-12-07 17:29:34.772808', '{"id": 13}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (624, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 3, "_registro": "Personal de control · Luciana Pedraza Montano", "usuario_id": 17, "_referencias": {"rol_id": "Personal de control", "usuario_id": "Luciana Pedraza Montano"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "usuario_id": 17}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (625, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 1, NULL, '{"id": 1, "_registro": "Colaborador: Luciana Pedraza Montano", "id_docente": 3, "_referencias": {"id_docente": "Vladimir Costas Cuba", "aprobado_por": "Admin ExaControl", "id_colaborador": "Luciana Pedraza Montano"}, "aprobado_por": 1, "id_colaborador": 17, "fecha_respuesta": "2026-11-24T21:29:39.282", "fecha_solicitud": "2026-11-23T21:29:39.282", "estado_solicitud": "APROBADO", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (626, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 3, "_registro": "Personal de control · Fernando Aguilar Rivas", "usuario_id": 18, "_referencias": {"rol_id": "Personal de control", "usuario_id": "Fernando Aguilar Rivas"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "usuario_id": 18}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (627, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 2, NULL, '{"id": 2, "_registro": "Colaborador: Fernando Aguilar Rivas", "id_docente": 3, "_referencias": {"id_docente": "Vladimir Costas Cuba", "aprobado_por": "Admin ExaControl", "id_colaborador": "Fernando Aguilar Rivas"}, "aprobado_por": 1, "id_colaborador": 18, "fecha_respuesta": "2026-11-28T21:29:39.282", "fecha_solicitud": "2026-11-27T21:29:39.282", "estado_solicitud": "APROBADO", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (628, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 3, NULL, '{"id": 3, "_registro": "Colaborador: Daniela Cruz Herrera", "id_docente": 3, "_referencias": {"id_docente": "Vladimir Costas Cuba", "id_colaborador": "Daniela Cruz Herrera"}, "aprobado_por": null, "id_colaborador": 19, "fecha_respuesta": null, "fecha_solicitud": "2026-12-05T21:29:39.282", "estado_solicitud": "PENDIENTE", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (629, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 4, NULL, '{"id": 4, "_registro": "Colaborador: Andres Lima Bernal", "id_docente": 3, "_referencias": {"id_docente": "Vladimir Costas Cuba", "aprobado_por": "Admin ExaControl", "id_colaborador": "Andres Lima Bernal"}, "aprobado_por": 1, "id_colaborador": 20, "fecha_respuesta": "2026-11-30T21:29:39.282", "fecha_solicitud": "2026-11-29T21:29:39.282", "estado_solicitud": "RECHAZADO", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (630, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 3, "_registro": "Personal de control · Camila Flores Gutierrez", "usuario_id": 21, "_referencias": {"rol_id": "Personal de control", "usuario_id": "Camila Flores Gutierrez"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "usuario_id": 21}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (631, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 5, NULL, '{"id": 5, "_registro": "Colaborador: Camila Flores Gutierrez", "id_docente": 3, "_referencias": {"id_docente": "Vladimir Costas Cuba", "aprobado_por": "Admin ExaControl", "id_colaborador": "Camila Flores Gutierrez"}, "aprobado_por": 1, "id_colaborador": 21, "fecha_respuesta": "2026-11-18T21:29:39.282", "fecha_solicitud": "2026-11-17T21:29:39.282", "estado_solicitud": "INACTIVO", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (632, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 6, NULL, '{"id": 6, "_registro": "Colaborador: Sebastian Vargas Orellana", "id_docente": 3, "_referencias": {"id_docente": "Vladimir Costas Cuba", "id_colaborador": "Sebastian Vargas Orellana"}, "aprobado_por": null, "id_colaborador": 22, "fecha_respuesta": null, "fecha_solicitud": "2026-12-07T21:29:39.529", "estado_solicitud": "PENDIENTE", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (633, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 3, "_registro": "Personal de control · Natalia Quispe Calle", "usuario_id": 23, "_referencias": {"rol_id": "Personal de control", "usuario_id": "Natalia Quispe Calle"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "usuario_id": 23}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (634, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 7, NULL, '{"id": 7, "_registro": "Colaborador: Natalia Quispe Calle", "id_docente": 4, "_referencias": {"id_docente": "Miriam Morales Serrudo", "aprobado_por": "Admin ExaControl", "id_colaborador": "Natalia Quispe Calle"}, "aprobado_por": 1, "id_colaborador": 23, "fecha_respuesta": "2026-12-03T21:29:39.282", "fecha_solicitud": "2026-12-02T21:29:39.282", "estado_solicitud": "APROBADO", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (635, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 8, NULL, '{"id": 8, "_registro": "Colaborador: Josue Medina Salinas", "id_docente": 4, "_referencias": {"id_docente": "Miriam Morales Serrudo", "id_colaborador": "Josue Medina Salinas"}, "aprobado_por": null, "id_colaborador": 24, "fecha_respuesta": null, "fecha_solicitud": "2026-12-06T21:29:39.282", "estado_solicitud": "PENDIENTE", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (636, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 3, "_registro": "Personal de control · Javier Mendoza Teran", "usuario_id": 27, "_referencias": {"rol_id": "Personal de control", "usuario_id": "Javier Mendoza Teran"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "usuario_id": 27}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (637, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 9, NULL, '{"id": 9, "_registro": "Colaborador: Javier Mendoza Teran", "id_docente": 5, "_referencias": {"id_docente": "Edgar Flores Tola", "aprobado_por": "Admin ExaControl", "id_colaborador": "Javier Mendoza Teran"}, "aprobado_por": 1, "id_colaborador": 27, "fecha_respuesta": "2026-12-02T21:29:39.282", "fecha_solicitud": "2026-12-01T21:29:39.282", "estado_solicitud": "APROBADO", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 9}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (638, NULL, 'CREACION', 'CRUD', 'usuario_rol', NULL, NULL, '{"rol_id": 3, "_registro": "Personal de control · Sofia Alvarado Coca", "usuario_id": 28, "_referencias": {"rol_id": "Personal de control", "usuario_id": "Sofia Alvarado Coca"}}', NULL, '2026-12-07 17:29:34.772808', '{"rol_id": 3, "usuario_id": 28}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (639, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 10, NULL, '{"id": 10, "_registro": "Colaborador: Sofia Alvarado Coca", "id_docente": 5, "_referencias": {"id_docente": "Edgar Flores Tola", "aprobado_por": "Admin ExaControl", "id_colaborador": "Sofia Alvarado Coca"}, "aprobado_por": 1, "id_colaborador": 28, "fecha_respuesta": "2026-11-26T21:29:39.282", "fecha_solicitud": "2026-11-25T21:29:39.282", "estado_solicitud": "APROBADO", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 10}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (640, NULL, 'CREACION', 'CRUD', 'docente_colaborador', 11, NULL, '{"id": 11, "_registro": "Colaborador: Miguel Vasquez Fuentes", "id_docente": 5, "_referencias": {"id_docente": "Edgar Flores Tola", "id_colaborador": "Miguel Vasquez Fuentes"}, "aprobado_por": null, "id_colaborador": 29, "fecha_respuesta": null, "fecha_solicitud": "2026-12-04T21:29:39.282", "estado_solicitud": "PENDIENTE", "correo_solicitado": null, "nombres_solicitados": null, "apellidos_solicitados": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 11}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (641, NULL, 'CREACION', 'CRUD', 'examen_controlador', 1, NULL, '{"id": 1, "_registro": "Colaborador: Luciana Pedraza Montano · Examen #1", "id_examen": 1, "deleted_at": null, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "asignado_por": "Vladimir Costas Cuba", "id_colaborador": "Luciana Pedraza Montano"}, "asignado_por": 3, "id_colaborador": 17, "rol_asignacion": "Control principal", "fecha_asignacion": "2026-12-07T21:29:39.573"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (642, NULL, 'CREACION', 'CRUD', 'examen_controlador', 2, NULL, '{"id": 2, "_registro": "Colaborador: Fernando Aguilar Rivas · Examen #1", "id_examen": 1, "deleted_at": null, "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "asignado_por": "Vladimir Costas Cuba", "id_colaborador": "Fernando Aguilar Rivas"}, "asignado_por": 3, "id_colaborador": 18, "rol_asignacion": "Apoyo de ingreso", "fecha_asignacion": "2026-12-07T21:29:39.579"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (643, NULL, 'CREACION', 'CRUD', 'examen_controlador', 3, NULL, '{"id": 3, "_registro": "Colaborador: Javier Mendoza Teran · Examen #3", "id_examen": 3, "deleted_at": null, "_referencias": {"id_examen": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "asignado_por": "Edgar Flores Tola", "id_colaborador": "Javier Mendoza Teran"}, "asignado_por": 5, "id_colaborador": 27, "rol_asignacion": "Control principal", "fecha_asignacion": "2026-12-07T21:29:39.582"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (644, NULL, 'CREACION', 'CRUD', 'examen_controlador', 4, NULL, '{"id": 4, "_registro": "Colaborador: Sofia Alvarado Coca · Examen #3", "id_examen": 3, "deleted_at": null, "_referencias": {"id_examen": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "asignado_por": "Edgar Flores Tola", "id_colaborador": "Sofia Alvarado Coca"}, "asignado_por": 5, "id_colaborador": 28, "rol_asignacion": "Apoyo de ingreso", "fecha_asignacion": "2026-12-07T21:29:39.586"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (645, NULL, 'CREACION', 'CRUD', 'codigos_qr', 1, NULL, '{"id": 1, "tipo": "personal", "_registro": "Alejandro Mamani Quispe", "examen_id": null, "expira_en": "2026-12-07T21:34:39.59", "generado_en": "2026-12-07T21:29:39.59", "_referencias": {"estudiante_id": "Alejandro Mamani Quispe"}, "estudiante_id": 1}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (646, NULL, 'CREACION', 'CRUD', 'codigos_qr', 2, NULL, '{"id": 2, "tipo": "personal", "_registro": "Gabriela Torrez Balderrama", "examen_id": null, "expira_en": "2026-12-07T21:24:39.59", "generado_en": "2026-12-07T21:19:39.59", "_referencias": {"estudiante_id": "Gabriela Torrez Balderrama"}, "estudiante_id": 2}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (647, NULL, 'CREACION', 'CRUD', 'incidencia_ingreso', 1, NULL, '{"id": 1, "_registro": "Elena Morales Vargas · NO_HABILITADO · Examen #1", "id_examen": 1, "fecha_hora": "2026-12-07T21:44:39.282", "descripcion": "Estudiante no figura en la lista habilitada para el examen de BD1.", "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Elena Morales Vargas", "registrado_por": "Juan Perez Condori"}, "ci_ingresado": null, "id_estudiante": 26, "registrado_por": 2, "cliente_sync_id": null, "tipo_incidencia": "NO_HABILITADO", "cod_sis_ingresado": "202100200", "nombre_referencial": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (648, NULL, 'CREACION', 'CRUD', 'incidencia_ingreso', 2, NULL, '{"id": 2, "_registro": "NO_ENCONTRADO · Examen #1", "id_examen": 1, "fecha_hora": "2026-12-07T21:51:39.282", "descripcion": "Codigo SIS no encontrado. Datos ingresados manualmente.", "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "registrado_por": "Juan Perez Condori"}, "ci_ingresado": "1234567", "id_estudiante": null, "registrado_por": 2, "cliente_sync_id": null, "tipo_incidencia": "NO_ENCONTRADO", "cod_sis_ingresado": "202199999", "nombre_referencial": "Carlos Gomez Pena"}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (649, NULL, 'CREACION', 'CRUD', 'incidencia_ingreso', 3, NULL, '{"id": 3, "_registro": "Gabriela Torrez Balderrama · QR_CADUCADO · Examen #1", "id_examen": 1, "fecha_hora": "2026-12-07T21:59:39.282", "descripcion": "El QR presentado expiro hace mas de 5 minutos.", "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Gabriela Torrez Balderrama", "registrado_por": "Juan Perez Condori"}, "ci_ingresado": null, "id_estudiante": 2, "registrado_por": 2, "cliente_sync_id": null, "tipo_incidencia": "QR_CADUCADO", "cod_sis_ingresado": "201901235", "nombre_referencial": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (650, NULL, 'CREACION', 'CRUD', 'incidencia_ingreso', 4, NULL, '{"id": 4, "_registro": "Alejandro Mamani Quispe · DOBLE_MARCACION · Examen #1", "id_examen": 1, "fecha_hora": "2026-12-07T22:14:39.282", "descripcion": "El QR ya fue escaneado. Posible intento de doble ingreso.", "_referencias": {"id_examen": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Alejandro Mamani Quispe", "registrado_por": "Juan Perez Condori"}, "ci_ingresado": null, "id_estudiante": 1, "registrado_por": 2, "cliente_sync_id": null, "tipo_incidencia": "DOBLE_MARCACION", "cod_sis_ingresado": "201901234", "nombre_referencial": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (651, NULL, 'CREACION', 'CRUD', 'incidencia_ingreso', 5, NULL, '{"id": 5, "_registro": "Diego Camacho Vargas · IDENTIDAD_NO_COINCIDE · Examen #4", "id_examen": 4, "fecha_hora": "2026-12-04T21:39:39.282", "descripcion": "El carnet presentado no corresponde al codigo SIS ingresado.", "_referencias": {"id_examen": "Examen: Algoritmos y Programación · Primer parcial · Laboratorio Informática 1 (FCyT)", "id_estudiante": "Diego Camacho Vargas", "registrado_por": "Juan Perez Condori"}, "ci_ingresado": "0000000", "id_estudiante": 3, "registrado_por": 2, "cliente_sync_id": null, "tipo_incidencia": "IDENTIDAD_NO_COINCIDE", "cod_sis_ingresado": "201901236", "nombre_referencial": null}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (652, NULL, 'CREACION', 'CRUD', 'examenes', 1, NULL, '{"id": 1, "estado": "PROGRAMADO", "_registro": "Examen: Bases de Datos I · Primer parcial · Laboratorio Informática 1 (FCyT)", "creado_en": "2026-12-07T21:29:39.291", "normas_ex": "Prohibido el uso de calculadoras. Material cerrado. Presentar carnet universitario.", "id_usuario": 3, "fue_editado": false, "tipo_examen": "Primer parcial", "_referencias": {"id_usuario": "Vladimir Costas Cuba", "id_reservaAmbiente": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-08"}, "id_EstadoExam": 1, "id_reservaAmbiente": 1}', NULL, '2026-12-07 17:29:34.772808', '{"id": 1}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (653, NULL, 'CREACION', 'CRUD', 'examenes', 2, NULL, '{"id": 2, "estado": "PROGRAMADO", "_registro": "Examen: Ingeniería de Software I · Segundo parcial · Aula A-101 (FCyT)", "creado_en": "2026-12-07T21:29:39.33", "normas_ex": "Se permite una hoja de apuntes A4 por ambos lados. Presentar carnet universitario.", "id_usuario": 4, "fue_editado": false, "tipo_examen": "Segundo parcial", "_referencias": {"id_usuario": "Miriam Morales Serrudo", "id_reservaAmbiente": "Reserva: Aula A-101 (FCyT) · 2026-12-08"}, "id_EstadoExam": 1, "id_reservaAmbiente": 2}', NULL, '2026-12-07 17:29:34.772808', '{"id": 2}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (654, NULL, 'CREACION', 'CRUD', 'examenes', 3, NULL, '{"id": 3, "estado": "PROGRAMADO", "_registro": "Examen: Redes de Computadoras · Final · Laboratorio Informática 2 (FCyT)", "creado_en": "2026-12-07T21:29:39.349", "normas_ex": "Examen de libro cerrado. Calculadora permitida. Presentar carnet.", "id_usuario": 5, "fue_editado": false, "tipo_examen": "Final", "_referencias": {"id_usuario": "Edgar Flores Tola", "id_reservaAmbiente": "Reserva: Laboratorio Informática 2 (FCyT) · 2026-12-09"}, "id_EstadoExam": 1, "id_reservaAmbiente": 3}', NULL, '2026-12-07 17:29:34.772808', '{"id": 3}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (655, NULL, 'CREACION', 'CRUD', 'examenes', 4, NULL, '{"id": 4, "estado": "FINALIZADO", "_registro": "Examen: Algoritmos y Programación · Primer parcial · Laboratorio Informática 1 (FCyT)", "creado_en": "2026-12-07T21:29:39.369", "normas_ex": "Examen de laboratorio. Prohibido el uso de internet.", "id_usuario": 3, "fue_editado": false, "tipo_examen": "Primer parcial", "_referencias": {"id_usuario": "Vladimir Costas Cuba", "id_reservaAmbiente": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-04"}, "id_EstadoExam": 2, "id_reservaAmbiente": 4}', NULL, '2026-12-07 17:29:34.772808', '{"id": 4}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (656, NULL, 'CREACION', 'CRUD', 'examenes', 5, NULL, '{"id": 5, "estado": "PROGRAMADO", "_registro": "Examen: Ingeniería de Software II · Segundo parcial · Aula A-101 (FCyT)", "creado_en": "2026-12-07T21:29:39.393", "normas_ex": "Hoja de notas permitida.", "id_usuario": 4, "fue_editado": true, "tipo_examen": "Segundo parcial", "_referencias": {"id_usuario": "Miriam Morales Serrudo", "id_reservaAmbiente": "Reserva: Aula A-101 (FCyT) · 2026-12-10"}, "id_EstadoExam": 1, "id_reservaAmbiente": 5}', NULL, '2026-12-07 17:29:34.772808', '{"id": 5}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (657, NULL, 'CREACION', 'CRUD', 'examenes', 6, NULL, '{"id": 6, "estado": "PROGRAMADO", "_registro": "Examen: Administración I · Primer parcial · Aula 101 (FCE)", "creado_en": "2026-12-07T21:29:39.426", "normas_ex": "Calculadora permitida. Solo modelos no programables. Presentar carnet.", "id_usuario": 6, "fue_editado": false, "tipo_examen": "Primer parcial", "_referencias": {"id_usuario": "Rosario Arteaga Uzquiano", "id_reservaAmbiente": "Reserva: Aula 101 (FCE) · 2026-12-11"}, "id_EstadoExam": 1, "id_reservaAmbiente": 6}', NULL, '2026-12-07 17:29:34.772808', '{"id": 6}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (658, NULL, 'CREACION', 'CRUD', 'examenes', 7, NULL, '{"id": 7, "estado": "PROGRAMADO", "_registro": "Examen: Psicología General · Segundo parcial · Aula 201 (FHCE)", "creado_en": "2026-12-07T21:29:39.447", "normas_ex": "Material de consulta permitido. Traer lapicero azul.", "id_usuario": 8, "fue_editado": false, "tipo_examen": "Segundo parcial", "_referencias": {"id_usuario": "Patricia Burgoa Tarifa", "id_reservaAmbiente": "Reserva: Aula 201 (FHCE) · 2026-12-12"}, "id_EstadoExam": 1, "id_reservaAmbiente": 7}', NULL, '2026-12-07 17:29:34.772808', '{"id": 7}', 'Sistema');
INSERT INTO public.bitacora_auditoria VALUES (659, NULL, 'CREACION', 'CRUD', 'examenes', 8, NULL, '{"id": 8, "estado": "CANCELADO", "_registro": "Examen: Algoritmos y Programación · Recuperatorio · Laboratorio Informática 1 (FCyT)", "creado_en": "2026-12-07T21:29:39.465", "normas_ex": "Cancelado por fuerza mayor.", "id_usuario": 3, "fue_editado": false, "tipo_examen": "Recuperatorio", "_referencias": {"id_usuario": "Vladimir Costas Cuba", "id_reservaAmbiente": "Reserva: Laboratorio Informática 1 (FCyT) · 2026-12-06"}, "id_EstadoExam": 1, "id_reservaAmbiente": 8}', NULL, '2026-12-07 17:29:34.772808', '{"id": 8}', 'Sistema');


--
-- Data for Name: cargas_estudiantes; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.cargas_estudiantes VALUES (1, 'padron_umss_2024_i.csv', '2026-12-07 21:29:36.486', 1, 28);


--
-- Data for Name: carrera_materia; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.carrera_materia VALUES (1, 1);
INSERT INTO public.carrera_materia VALUES (1, 2);
INSERT INTO public.carrera_materia VALUES (1, 3);
INSERT INTO public.carrera_materia VALUES (1, 4);
INSERT INTO public.carrera_materia VALUES (1, 5);
INSERT INTO public.carrera_materia VALUES (1, 6);
INSERT INTO public.carrera_materia VALUES (1, 7);
INSERT INTO public.carrera_materia VALUES (1, 8);
INSERT INTO public.carrera_materia VALUES (1, 9);
INSERT INTO public.carrera_materia VALUES (1, 10);
INSERT INTO public.carrera_materia VALUES (1, 11);
INSERT INTO public.carrera_materia VALUES (1, 12);
INSERT INTO public.carrera_materia VALUES (2, 13);
INSERT INTO public.carrera_materia VALUES (2, 14);
INSERT INTO public.carrera_materia VALUES (2, 15);
INSERT INTO public.carrera_materia VALUES (2, 16);
INSERT INTO public.carrera_materia VALUES (2, 17);
INSERT INTO public.carrera_materia VALUES (2, 18);
INSERT INTO public.carrera_materia VALUES (2, 19);
INSERT INTO public.carrera_materia VALUES (2, 20);
INSERT INTO public.carrera_materia VALUES (2, 9);
INSERT INTO public.carrera_materia VALUES (2, 2);
INSERT INTO public.carrera_materia VALUES (3, 21);
INSERT INTO public.carrera_materia VALUES (3, 22);
INSERT INTO public.carrera_materia VALUES (3, 23);
INSERT INTO public.carrera_materia VALUES (3, 24);
INSERT INTO public.carrera_materia VALUES (3, 25);
INSERT INTO public.carrera_materia VALUES (3, 9);
INSERT INTO public.carrera_materia VALUES (3, 10);
INSERT INTO public.carrera_materia VALUES (4, 26);
INSERT INTO public.carrera_materia VALUES (4, 27);
INSERT INTO public.carrera_materia VALUES (4, 28);
INSERT INTO public.carrera_materia VALUES (4, 29);
INSERT INTO public.carrera_materia VALUES (4, 30);
INSERT INTO public.carrera_materia VALUES (5, 31);
INSERT INTO public.carrera_materia VALUES (5, 32);
INSERT INTO public.carrera_materia VALUES (5, 33);
INSERT INTO public.carrera_materia VALUES (5, 34);
INSERT INTO public.carrera_materia VALUES (6, 35);
INSERT INTO public.carrera_materia VALUES (6, 36);
INSERT INTO public.carrera_materia VALUES (6, 37);
INSERT INTO public.carrera_materia VALUES (6, 38);
INSERT INTO public.carrera_materia VALUES (6, 39);
INSERT INTO public.carrera_materia VALUES (6, 40);
INSERT INTO public.carrera_materia VALUES (6, 41);
INSERT INTO public.carrera_materia VALUES (7, 37);
INSERT INTO public.carrera_materia VALUES (7, 42);
INSERT INTO public.carrera_materia VALUES (7, 43);
INSERT INTO public.carrera_materia VALUES (7, 44);
INSERT INTO public.carrera_materia VALUES (7, 45);
INSERT INTO public.carrera_materia VALUES (8, 39);
INSERT INTO public.carrera_materia VALUES (8, 40);
INSERT INTO public.carrera_materia VALUES (8, 46);
INSERT INTO public.carrera_materia VALUES (8, 47);
INSERT INTO public.carrera_materia VALUES (8, 48);
INSERT INTO public.carrera_materia VALUES (9, 49);
INSERT INTO public.carrera_materia VALUES (9, 50);
INSERT INTO public.carrera_materia VALUES (9, 38);
INSERT INTO public.carrera_materia VALUES (9, 51);
INSERT INTO public.carrera_materia VALUES (10, 52);
INSERT INTO public.carrera_materia VALUES (10, 53);
INSERT INTO public.carrera_materia VALUES (10, 54);
INSERT INTO public.carrera_materia VALUES (10, 55);
INSERT INTO public.carrera_materia VALUES (10, 56);
INSERT INTO public.carrera_materia VALUES (10, 57);
INSERT INTO public.carrera_materia VALUES (11, 58);
INSERT INTO public.carrera_materia VALUES (11, 59);
INSERT INTO public.carrera_materia VALUES (11, 60);
INSERT INTO public.carrera_materia VALUES (11, 61);
INSERT INTO public.carrera_materia VALUES (12, 62);
INSERT INTO public.carrera_materia VALUES (12, 63);
INSERT INTO public.carrera_materia VALUES (12, 64);
INSERT INTO public.carrera_materia VALUES (12, 65);
INSERT INTO public.carrera_materia VALUES (13, 66);
INSERT INTO public.carrera_materia VALUES (13, 67);
INSERT INTO public.carrera_materia VALUES (13, 68);
INSERT INTO public.carrera_materia VALUES (13, 69);
INSERT INTO public.carrera_materia VALUES (13, 70);
INSERT INTO public.carrera_materia VALUES (13, 71);
INSERT INTO public.carrera_materia VALUES (14, 72);
INSERT INTO public.carrera_materia VALUES (14, 73);
INSERT INTO public.carrera_materia VALUES (14, 74);
INSERT INTO public.carrera_materia VALUES (14, 75);
INSERT INTO public.carrera_materia VALUES (15, 76);
INSERT INTO public.carrera_materia VALUES (15, 77);
INSERT INTO public.carrera_materia VALUES (15, 78);
INSERT INTO public.carrera_materia VALUES (15, 79);
INSERT INTO public.carrera_materia VALUES (15, 80);
INSERT INTO public.carrera_materia VALUES (15, 81);


--
-- Data for Name: carreras; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.carreras VALUES (1, 1, 'Ingeniería de Sistemas');
INSERT INTO public.carreras VALUES (2, 1, 'Ingeniería Informática');
INSERT INTO public.carreras VALUES (3, 1, 'Ingeniería Civil');
INSERT INTO public.carreras VALUES (4, 1, 'Ingeniería Electrónica');
INSERT INTO public.carreras VALUES (5, 1, 'Ingeniería Química');
INSERT INTO public.carreras VALUES (6, 2, 'Administración de Empresas');
INSERT INTO public.carreras VALUES (7, 2, 'Contaduría Pública');
INSERT INTO public.carreras VALUES (8, 2, 'Economía');
INSERT INTO public.carreras VALUES (9, 2, 'Ingeniería Comercial');
INSERT INTO public.carreras VALUES (10, 3, 'Psicología');
INSERT INTO public.carreras VALUES (11, 3, 'Comunicación Social');
INSERT INTO public.carreras VALUES (12, 3, 'Ciencias de la Educación');
INSERT INTO public.carreras VALUES (13, 4, 'Derecho');
INSERT INTO public.carreras VALUES (14, 4, 'Ciencias Políticas');
INSERT INTO public.carreras VALUES (15, 5, 'Medicina');


--
-- Data for Name: codigos_qr; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.codigos_qr VALUES (1, 1, 'qr_test_alejandro_bd1_a1b2c3d4e5f6', '2026-12-07 21:29:39.59', '2026-12-07 21:34:39.59', 'personal', NULL);
INSERT INTO public.codigos_qr VALUES (2, 2, 'qr_test_gabriela_expirado_zz9988aa77', '2026-12-07 21:19:39.59', '2026-12-07 21:24:39.59', 'personal', NULL);


--
-- Data for Name: docente_colaborador; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.docente_colaborador VALUES (1, 3, 17, 'APROBADO', 1, '2026-11-23 21:29:39.282', '2026-11-24 21:29:39.282', NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (2, 3, 18, 'APROBADO', 1, '2026-11-27 21:29:39.282', '2026-11-28 21:29:39.282', NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (3, 3, 19, 'PENDIENTE', NULL, '2026-12-05 21:29:39.282', NULL, NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (4, 3, 20, 'RECHAZADO', 1, '2026-11-29 21:29:39.282', '2026-11-30 21:29:39.282', NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (5, 3, 21, 'INACTIVO', 1, '2026-11-17 21:29:39.282', '2026-11-18 21:29:39.282', NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (6, 3, 22, 'PENDIENTE', NULL, '2026-12-07 21:29:39.529', NULL, NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (7, 4, 23, 'APROBADO', 1, '2026-12-02 21:29:39.282', '2026-12-03 21:29:39.282', NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (8, 4, 24, 'PENDIENTE', NULL, '2026-12-06 21:29:39.282', NULL, NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (9, 5, 27, 'APROBADO', 1, '2026-12-01 21:29:39.282', '2026-12-02 21:29:39.282', NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (10, 5, 28, 'APROBADO', 1, '2026-11-25 21:29:39.282', '2026-11-26 21:29:39.282', NULL, NULL, NULL);
INSERT INTO public.docente_colaborador VALUES (11, 5, 29, 'PENDIENTE', NULL, '2026-12-04 21:29:39.282', NULL, NULL, NULL, NULL);


--
-- Data for Name: ejecuciones_respaldo; Type: TABLE DATA; Schema: public; Owner: -
--



--
-- Data for Name: estudiantes; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.estudiantes VALUES (1, '8765432', 'Alejandro', 1, 'Mamani Quispe', '201901234', 12, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (2, '7654321', 'Gabriela', 1, 'Torrez Balderrama', '201901235', 13, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (3, '6543210', 'Diego', 1, 'Camacho Vargas', '201901236', 14, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (4, '5432109', 'Valeria', 1, 'Rojas Quiroga', '201901237', 15, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (5, '4321098', 'Rodrigo', 1, 'Soto Villarroel', '201901238', 16, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (6, '9876543', 'Luciana', 1, 'Pedraza Montano', '202001001', 17, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (7, '8765430', 'Fernando', 1, 'Aguilar Rivas', '202001002', 18, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (8, '7654328', 'Daniela', 1, 'Cruz Herrera', '202001003', 19, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (9, '6543217', 'Andres', 1, 'Lima Bernal', '202001004', 20, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (10, '5432106', 'Camila', 1, 'Flores Gutierrez', '202001005', 21, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (11, '4321095', 'Sebastian', 1, 'Vargas Orellana', '202101010', 22, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (12, '3210984', 'Natalia', 1, 'Quispe Calle', '202101011', 23, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (13, '2109873', 'Josue', 1, 'Medina Salinas', '202101012', 24, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (14, '1098762', 'Andrea', 1, 'Heredia Ponce', '202101013', 25, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (15, '9988776', 'Pablo', 1, 'Gutierrez Chavez', '202101014', 26, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (16, '8877665', 'Javier', 1, 'Mendoza Teran', '202001050', 27, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (17, '7766554', 'Sofia', 1, 'Alvarado Coca', '202001051', 28, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (18, '6655443', 'Miguel', 1, 'Vasquez Fuentes', '202001052', 29, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (19, '5544332', 'Isabella', 1, 'Pardo Daza', '202001053', 30, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (20, '4433221', 'Emilio', 1, 'Romero Bejarano', '202001054', 31, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (21, '3322110', 'Valentina', 1, 'Sandoval Rada', '202000100', 32, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (22, '2211009', 'Nicolas', 1, 'Vega Mostacedo', '202000101', 33, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (23, '1100998', 'Mariana', 1, 'Ibanez Cortez', '202000102', 34, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (24, '9900887', 'Claudio', 1, 'Ramos Antelo', '202000103', 35, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (25, '8800776', 'Paulina', 1, 'Cespedes Arana', '202000104', 36, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (26, '7700665', 'Elena', 1, 'Morales Vargas', '202100200', 37, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (27, '6600554', 'Marcos', 1, 'Ortiz Villalobos', '202100201', 38, NULL, false, NULL, 1);
INSERT INTO public.estudiantes VALUES (28, '5500443', 'Cindy', 1, 'Cabrera Soliz', '202100202', 39, NULL, false, NULL, 1);


--
-- Data for Name: examen_carrera_materia; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.examen_carrera_materia VALUES (1, 1, 2);
INSERT INTO public.examen_carrera_materia VALUES (2, 1, 4);
INSERT INTO public.examen_carrera_materia VALUES (3, 1, 7);
INSERT INTO public.examen_carrera_materia VALUES (4, 1, 1);
INSERT INTO public.examen_carrera_materia VALUES (5, 1, 5);
INSERT INTO public.examen_carrera_materia VALUES (6, 6, 35);
INSERT INTO public.examen_carrera_materia VALUES (7, 10, 52);
INSERT INTO public.examen_carrera_materia VALUES (8, 1, 1);


--
-- Data for Name: examen_controlador; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.examen_controlador VALUES (1, 1, 17, 3, '2026-12-07 21:29:39.573', 'Control principal', NULL);
INSERT INTO public.examen_controlador VALUES (2, 1, 18, 3, '2026-12-07 21:29:39.579', 'Apoyo de ingreso', NULL);
INSERT INTO public.examen_controlador VALUES (3, 3, 27, 5, '2026-12-07 21:29:39.582', 'Control principal', NULL);
INSERT INTO public.examen_controlador VALUES (4, 3, 28, 5, '2026-12-07 21:29:39.586', 'Apoyo de ingreso', NULL);


--
-- Data for Name: examen_estudiante; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.examen_estudiante VALUES (1, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (2, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (3, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (4, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (5, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (6, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (7, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (8, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (9, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (10, 1, true, NULL);
INSERT INTO public.examen_estudiante VALUES (6, 2, true, NULL);
INSERT INTO public.examen_estudiante VALUES (7, 2, true, NULL);
INSERT INTO public.examen_estudiante VALUES (8, 2, true, NULL);
INSERT INTO public.examen_estudiante VALUES (11, 2, true, NULL);
INSERT INTO public.examen_estudiante VALUES (12, 2, true, NULL);
INSERT INTO public.examen_estudiante VALUES (13, 2, true, NULL);
INSERT INTO public.examen_estudiante VALUES (6, 3, true, NULL);
INSERT INTO public.examen_estudiante VALUES (7, 3, true, NULL);
INSERT INTO public.examen_estudiante VALUES (8, 3, true, NULL);
INSERT INTO public.examen_estudiante VALUES (14, 3, true, NULL);
INSERT INTO public.examen_estudiante VALUES (15, 3, true, NULL);
INSERT INTO public.examen_estudiante VALUES (1, 4, true, NULL);
INSERT INTO public.examen_estudiante VALUES (2, 4, true, NULL);
INSERT INTO public.examen_estudiante VALUES (3, 4, true, NULL);
INSERT INTO public.examen_estudiante VALUES (4, 4, true, NULL);
INSERT INTO public.examen_estudiante VALUES (5, 4, true, NULL);
INSERT INTO public.examen_estudiante VALUES (6, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (7, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (11, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (12, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (13, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (14, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (16, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (17, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (18, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (19, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (20, 5, true, NULL);
INSERT INTO public.examen_estudiante VALUES (21, 6, true, NULL);
INSERT INTO public.examen_estudiante VALUES (22, 6, true, NULL);
INSERT INTO public.examen_estudiante VALUES (23, 6, true, NULL);
INSERT INTO public.examen_estudiante VALUES (24, 6, true, NULL);
INSERT INTO public.examen_estudiante VALUES (25, 6, true, NULL);
INSERT INTO public.examen_estudiante VALUES (26, 7, true, NULL);
INSERT INTO public.examen_estudiante VALUES (27, 7, true, NULL);
INSERT INTO public.examen_estudiante VALUES (28, 7, true, NULL);


--
-- Data for Name: examenes; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.examenes VALUES (1, '2026-12-07 21:29:39.291', 1, 1, 3, 'Prohibido el uso de calculadoras. Material cerrado. Presentar carnet universitario.', 'Primer parcial', 'PROGRAMADO', false);
INSERT INTO public.examenes VALUES (2, '2026-12-07 21:29:39.33', 1, 2, 4, 'Se permite una hoja de apuntes A4 por ambos lados. Presentar carnet universitario.', 'Segundo parcial', 'PROGRAMADO', false);
INSERT INTO public.examenes VALUES (3, '2026-12-07 21:29:39.349', 1, 3, 5, 'Examen de libro cerrado. Calculadora permitida. Presentar carnet.', 'Final', 'PROGRAMADO', false);
INSERT INTO public.examenes VALUES (4, '2026-12-07 21:29:39.369', 2, 4, 3, 'Examen de laboratorio. Prohibido el uso de internet.', 'Primer parcial', 'FINALIZADO', false);
INSERT INTO public.examenes VALUES (5, '2026-12-07 21:29:39.393', 1, 5, 4, 'Hoja de notas permitida.', 'Segundo parcial', 'PROGRAMADO', true);
INSERT INTO public.examenes VALUES (6, '2026-12-07 21:29:39.426', 1, 6, 6, 'Calculadora permitida. Solo modelos no programables. Presentar carnet.', 'Primer parcial', 'PROGRAMADO', false);
INSERT INTO public.examenes VALUES (7, '2026-12-07 21:29:39.447', 1, 7, 8, 'Material de consulta permitido. Traer lapicero azul.', 'Segundo parcial', 'PROGRAMADO', false);
INSERT INTO public.examenes VALUES (8, '2026-12-07 21:29:39.465', 1, 8, 3, 'Cancelado por fuerza mayor.', 'Recuperatorio', 'CANCELADO', false);


--
-- Data for Name: expulsion; Type: TABLE DATA; Schema: public; Owner: -
--



--
-- Data for Name: facultades; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.facultades VALUES (1, 'Facultad de Ciencias y Tecnología (FCyT)');
INSERT INTO public.facultades VALUES (2, 'Facultad de Ciencias Económicas (FCE)');
INSERT INTO public.facultades VALUES (3, 'Facultad de Humanidades y Ciencias de la Educación (FHCE)');
INSERT INTO public.facultades VALUES (4, 'Facultad de Ciencias Jurídicas y Políticas (FCJP)');
INSERT INTO public.facultades VALUES (5, 'Facultad de Medicina (FM)');


--
-- Data for Name: fotos_estudiante; Type: TABLE DATA; Schema: public; Owner: -
--



--
-- Data for Name: horario_fijo; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.horario_fijo VALUES (1, 'Periodo 1', NULL, '06:45:00', '08:15:00');
INSERT INTO public.horario_fijo VALUES (2, 'Periodo 2', NULL, '08:15:00', '09:45:00');
INSERT INTO public.horario_fijo VALUES (3, 'Periodo 3', NULL, '09:45:00', '11:15:00');
INSERT INTO public.horario_fijo VALUES (4, 'Periodo 4', NULL, '11:15:00', '12:45:00');
INSERT INTO public.horario_fijo VALUES (5, 'Periodo 5', NULL, '12:45:00', '14:15:00');
INSERT INTO public.horario_fijo VALUES (6, 'Periodo 6', NULL, '14:15:00', '15:45:00');
INSERT INTO public.horario_fijo VALUES (7, 'Periodo 7', NULL, '15:45:00', '17:15:00');
INSERT INTO public.horario_fijo VALUES (8, 'Periodo 8', NULL, '17:15:00', '18:45:00');
INSERT INTO public.horario_fijo VALUES (9, 'Periodo 9', NULL, '18:45:00', '20:15:00');
INSERT INTO public.horario_fijo VALUES (10, 'Periodo 10', NULL, '20:15:00', '21:45:00');


--
-- Data for Name: incidencia_ingreso; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.incidencia_ingreso VALUES (1, 1, 2, 26, '202100200', NULL, NULL, 'NO_HABILITADO', 'Estudiante no figura en la lista habilitada para el examen de BD1.', '2026-12-07 21:44:39.282', NULL);
INSERT INTO public.incidencia_ingreso VALUES (2, 1, 2, NULL, '202199999', '1234567', 'Carlos Gomez Pena', 'NO_ENCONTRADO', 'Codigo SIS no encontrado. Datos ingresados manualmente.', '2026-12-07 21:51:39.282', NULL);
INSERT INTO public.incidencia_ingreso VALUES (3, 1, 2, 2, '201901235', NULL, NULL, 'QR_CADUCADO', 'El QR presentado expiro hace mas de 5 minutos.', '2026-12-07 21:59:39.282', NULL);
INSERT INTO public.incidencia_ingreso VALUES (4, 1, 2, 1, '201901234', NULL, NULL, 'DOBLE_MARCACION', 'El QR ya fue escaneado. Posible intento de doble ingreso.', '2026-12-07 22:14:39.282', NULL);
INSERT INTO public.incidencia_ingreso VALUES (5, 4, 2, 3, '201901236', '0000000', NULL, 'IDENTIDAD_NO_COINCIDE', 'El carnet presentado no corresponde al codigo SIS ingresado.', '2026-12-04 21:39:39.282', NULL);


--
-- Data for Name: ingresos; Type: TABLE DATA; Schema: public; Owner: -
--



--
-- Data for Name: materias; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.materias VALUES (1, 'ALG', 'Algoritmos y Programación');
INSERT INTO public.materias VALUES (2, 'BD1', 'Bases de Datos I');
INSERT INTO public.materias VALUES (3, 'BD2', 'Bases de Datos II');
INSERT INTO public.materias VALUES (4, 'ISW1', 'Ingeniería de Software I');
INSERT INTO public.materias VALUES (5, 'ISW2', 'Ingeniería de Software II');
INSERT INTO public.materias VALUES (6, 'SO', 'Sistemas Operativos');
INSERT INTO public.materias VALUES (7, 'REDES', 'Redes de Computadoras');
INSERT INTO public.materias VALUES (8, 'IA1', 'Inteligencia Artificial I');
INSERT INTO public.materias VALUES (9, 'CALCI', 'Cálculo I');
INSERT INTO public.materias VALUES (10, 'CALCII', 'Cálculo II');
INSERT INTO public.materias VALUES (11, 'ALG-LIN', 'Álgebra Lineal');
INSERT INTO public.materias VALUES (12, 'PROB', 'Probabilidad y Estadística');
INSERT INTO public.materias VALUES (13, 'PROG-F', 'Programación Funcional');
INSERT INTO public.materias VALUES (14, 'PROG-W', 'Programación Web');
INSERT INTO public.materias VALUES (15, 'SI1', 'Sistemas de Información I');
INSERT INTO public.materias VALUES (16, 'SI2', 'Sistemas de Información II');
INSERT INTO public.materias VALUES (17, 'IA2', 'Inteligencia Artificial II');
INSERT INTO public.materias VALUES (18, 'CD', 'Ciencia de Datos');
INSERT INTO public.materias VALUES (19, 'ML', 'Machine Learning');
INSERT INTO public.materias VALUES (20, 'ARQ-SW', 'Arquitectura de Software');
INSERT INTO public.materias VALUES (21, 'EST1', 'Estática');
INSERT INTO public.materias VALUES (22, 'DIN', 'Dinámica');
INSERT INTO public.materias VALUES (23, 'HORMIG', 'Hormigón Armado');
INSERT INTO public.materias VALUES (24, 'HIDRO', 'Hidráulica');
INSERT INTO public.materias VALUES (25, 'SUELOS', 'Mecánica de Suelos');
INSERT INTO public.materias VALUES (26, 'CIR1', 'Circuitos Eléctricos I');
INSERT INTO public.materias VALUES (27, 'ELECT', 'Electrónica Analógica');
INSERT INTO public.materias VALUES (28, 'DIGI', 'Electrónica Digital');
INSERT INTO public.materias VALUES (29, 'MICRO', 'Microprocesadores');
INSERT INTO public.materias VALUES (30, 'CTRL', 'Control Automático');
INSERT INTO public.materias VALUES (31, 'QIM-ORG', 'Química Orgánica');
INSERT INTO public.materias VALUES (32, 'QIM-ING', 'Química Inorgánica');
INSERT INTO public.materias VALUES (33, 'TERM', 'Termodinámica Química');
INSERT INTO public.materias VALUES (34, 'OP-UNIT', 'Operaciones Unitarias');
INSERT INTO public.materias VALUES (35, 'ADM1', 'Administración I');
INSERT INTO public.materias VALUES (36, 'ADM2', 'Administración II');
INSERT INTO public.materias VALUES (37, 'CONT1', 'Contabilidad General');
INSERT INTO public.materias VALUES (38, 'MKTG', 'Fundamentos de Marketing');
INSERT INTO public.materias VALUES (39, 'ECON-MICR', 'Microeconomía');
INSERT INTO public.materias VALUES (40, 'ECON-MACR', 'Macroeconomía');
INSERT INTO public.materias VALUES (41, 'FIN', 'Finanzas Empresariales');
INSERT INTO public.materias VALUES (42, 'CONT2', 'Contabilidad de Costos');
INSERT INTO public.materias VALUES (43, 'IMP', 'Tributación y Derecho Tributario');
INSERT INTO public.materias VALUES (44, 'AUD', 'Auditoría Financiera');
INSERT INTO public.materias VALUES (45, 'CONT-PUB', 'Contabilidad Gubernamental');
INSERT INTO public.materias VALUES (46, 'ECON-INT', 'Economía Internacional');
INSERT INTO public.materias VALUES (47, 'MAT-ECO', 'Matemáticas para Economistas');
INSERT INTO public.materias VALUES (48, 'ECON-DES', 'Economía del Desarrollo');
INSERT INTO public.materias VALUES (49, 'LOG', 'Logística y Cadena de Suministro');
INSERT INTO public.materias VALUES (50, 'COM-INT', 'Comercio Internacional');
INSERT INTO public.materias VALUES (51, 'NEGOC', 'Negociación Empresarial');
INSERT INTO public.materias VALUES (52, 'PSI-GEN', 'Psicología General');
INSERT INTO public.materias VALUES (53, 'PSI-SOC', 'Psicología Social');
INSERT INTO public.materias VALUES (54, 'PSI-CLIN', 'Psicología Clínica');
INSERT INTO public.materias VALUES (55, 'PSI-EDU', 'Psicología Educativa');
INSERT INTO public.materias VALUES (56, 'NEURO', 'Neuropsicología');
INSERT INTO public.materias VALUES (57, 'EVAL-PSI', 'Evaluación Psicológica');
INSERT INTO public.materias VALUES (58, 'COM-TH', 'Teorías de la Comunicación');
INSERT INTO public.materias VALUES (59, 'PERIOD', 'Periodismo Digital');
INSERT INTO public.materias VALUES (60, 'PUBLI', 'Publicidad y Propaganda');
INSERT INTO public.materias VALUES (61, 'RAD-TV', 'Producción Radial y Televisiva');
INSERT INTO public.materias VALUES (62, 'PED', 'Pedagogía General');
INSERT INTO public.materias VALUES (63, 'DID', 'Didáctica');
INSERT INTO public.materias VALUES (64, 'EVAL-EDU', 'Evaluación Educativa');
INSERT INTO public.materias VALUES (65, 'CUR', 'Currículo y Planificación');
INSERT INTO public.materias VALUES (66, 'DER-CIV', 'Derecho Civil I');
INSERT INTO public.materias VALUES (67, 'DER-PEN', 'Derecho Penal');
INSERT INTO public.materias VALUES (68, 'DER-CON', 'Derecho Constitucional');
INSERT INTO public.materias VALUES (69, 'DER-LAB', 'Derecho Laboral');
INSERT INTO public.materias VALUES (70, 'DER-COM', 'Derecho Comercial');
INSERT INTO public.materias VALUES (71, 'PROCE', 'Derecho Procesal Civil');
INSERT INTO public.materias VALUES (72, 'POL-TH', 'Teoría Política');
INSERT INTO public.materias VALUES (73, 'REL-INT', 'Relaciones Internacionales');
INSERT INTO public.materias VALUES (74, 'POL-BOL', 'Política Boliviana');
INSERT INTO public.materias VALUES (75, 'ADM-PUB', 'Administración Pública');
INSERT INTO public.materias VALUES (76, 'ANAT', 'Anatomía Humana');
INSERT INTO public.materias VALUES (77, 'FISIOL', 'Fisiología');
INSERT INTO public.materias VALUES (78, 'BIOQUIM', 'Bioquímica');
INSERT INTO public.materias VALUES (79, 'PATOL', 'Patología General');
INSERT INTO public.materias VALUES (80, 'FARMA', 'Farmacología');
INSERT INTO public.materias VALUES (81, 'MED-INT', 'Medicina Interna');


--
-- Data for Name: modulos; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.modulos VALUES (1, 'Usuarios', true);
INSERT INTO public.modulos VALUES (2, 'Roles', true);
INSERT INTO public.modulos VALUES (3, 'Examenes', true);
INSERT INTO public.modulos VALUES (4, 'Estudiantes', true);
INSERT INTO public.modulos VALUES (5, 'Auditoria', true);
INSERT INTO public.modulos VALUES (6, 'Ambientes', true);
INSERT INTO public.modulos VALUES (7, 'Portal Estudiante', true);
INSERT INTO public.modulos VALUES (8, 'Control de ingreso', true);
INSERT INTO public.modulos VALUES (9, 'Registro de ingresos', true);
INSERT INTO public.modulos VALUES (10, 'Incidencias', true);
INSERT INTO public.modulos VALUES (11, 'Colaboradores', true);
INSERT INTO public.modulos VALUES (12, 'Expulsiones', true);
INSERT INTO public.modulos VALUES (13, 'Ingresos', true);
INSERT INTO public.modulos VALUES (14, 'Observaciones', true);
INSERT INTO public.modulos VALUES (15, 'Casos Excepcionales', true);


--
-- Data for Name: permisos; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.permisos VALUES (1, 1, 'usuarios.ver', 'Ver listado de usuarios');
INSERT INTO public.permisos VALUES (2, 1, 'usuarios.crear', 'Crear nuevos usuarios');
INSERT INTO public.permisos VALUES (3, 1, 'usuarios.editar', 'Editar usuarios existentes');
INSERT INTO public.permisos VALUES (4, 1, 'usuarios.desactivar', 'Desactivar/dar de baja usuarios');
INSERT INTO public.permisos VALUES (5, 2, 'roles.ver', 'Ver listado de roles');
INSERT INTO public.permisos VALUES (6, 2, 'roles.crear', 'Crear nuevos roles');
INSERT INTO public.permisos VALUES (7, 2, 'roles.editar', 'Editar roles existentes');
INSERT INTO public.permisos VALUES (8, 2, 'roles.eliminar', 'Eliminar roles dinamicos');
INSERT INTO public.permisos VALUES (9, 3, 'examenes.ver', 'Ver listado de examenes');
INSERT INTO public.permisos VALUES (10, 3, 'examenes.crear', 'Crear nuevos examenes');
INSERT INTO public.permisos VALUES (11, 3, 'examenes.editar', 'Editar examenes');
INSERT INTO public.permisos VALUES (12, 3, 'examenes.eliminar', 'Eliminar examenes');
INSERT INTO public.permisos VALUES (13, 4, 'estudiantes.ver', 'Ver listado de estudiantes');
INSERT INTO public.permisos VALUES (14, 4, 'estudiantes.cargar', 'Cargar padron de estudiantes');
INSERT INTO public.permisos VALUES (15, 4, 'estudiantes.habilitar', 'Habilitar/inhabilitar estudiantes');
INSERT INTO public.permisos VALUES (16, 5, 'auditoria.ver', 'Ver bitacora de auditoria');
INSERT INTO public.permisos VALUES (17, 6, 'ambientes.ver', 'Ver listado de ambientes');
INSERT INTO public.permisos VALUES (18, 6, 'ambientes.editar', 'Editar ambientes (Admin)');
INSERT INTO public.permisos VALUES (19, 6, 'ambientes.registrar_reserva', 'Registrar reserva de ambiente (Docente)');
INSERT INTO public.permisos VALUES (20, 6, 'ambientes.cancelar_reserva', 'Cancelar reserva de ambiente (Docente)');
INSERT INTO public.permisos VALUES (21, 7, 'portal_estudiante.ver_examenes', 'Ver examenes habilitados (Estudiante)');
INSERT INTO public.permisos VALUES (22, 7, 'portal_estudiante.generar_qr', 'Generar codigo QR de ingreso (Estudiante)');
INSERT INTO public.permisos VALUES (23, 8, 'control_ingreso.ver_examenes_asignados', 'Ver examenes asignados (Control)');
INSERT INTO public.permisos VALUES (24, 8, 'control_ingreso.escanear_qr', 'Escanear QR de estudiantes (Control)');
INSERT INTO public.permisos VALUES (25, 8, 'control_ingreso.registro_manual', 'Registro manual de ingreso (Control)');
INSERT INTO public.permisos VALUES (26, 9, 'registro_ingresos.ver', 'Ver lista de ingresos del examen');
INSERT INTO public.permisos VALUES (27, 10, 'incidencias.ver', 'Ver incidencias del examen');
INSERT INTO public.permisos VALUES (28, 10, 'incidencias.registrar', 'Registrar incidencias de ingreso');
INSERT INTO public.permisos VALUES (29, 11, 'colaboradores.ver', 'Ver nomina de colaboradores (Docente)');
INSERT INTO public.permisos VALUES (30, 11, 'colaboradores.solicitar', 'Solicitar colaborador (Docente)');
INSERT INTO public.permisos VALUES (31, 11, 'colaboradores.asignar_examen', 'Asignar colaborador a examen (Docente)');
INSERT INTO public.permisos VALUES (32, 11, 'colaboradores.desasignar_examen', 'Desasignar colaborador de examen (Docente)');
INSERT INTO public.permisos VALUES (33, 11, 'colaboradores.dar_de_baja', 'Dar de baja colaborador de la nomina (Docente)');
INSERT INTO public.permisos VALUES (34, 11, 'colaboradores.ver_solicitudes', 'Ver solicitudes de colaboracion (Administrador)');
INSERT INTO public.permisos VALUES (35, 11, 'colaboradores.aprobar', 'Aprobar/rechazar solicitudes (Administrador)');
INSERT INTO public.permisos VALUES (36, 12, 'expulsiones.ver', 'Ver expulsiones de estudiantes');
INSERT INTO public.permisos VALUES (37, 12, 'expulsiones.registrar', 'Registrar expulsion de estudiante');
INSERT INTO public.permisos VALUES (38, 13, 'ingresos.descargar_reporte', 'Descargar reporte de ingresos del examen (HU17)');
INSERT INTO public.permisos VALUES (39, 14, 'observaciones.descargar_reporte', 'Descargar reporte de observaciones del examen (HU18)');
INSERT INTO public.permisos VALUES (40, 15, 'casos_excepcionales.registrar', 'Registrar ingreso por caso excepcional (HU20)');


--
-- Data for Name: programacion_respaldos; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.programacion_respaldos VALUES (1, NULL, NULL, NULL, false, NULL);


--
-- Data for Name: reserva_ambiente; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.reserva_ambiente VALUES (1, '2026-12-08', 1, 3, 'RESERVADO', 2);
INSERT INTO public.reserva_ambiente VALUES (2, '2026-12-08', 3, 4, 'RESERVADO', 3);
INSERT INTO public.reserva_ambiente VALUES (3, '2026-12-09', 2, 5, 'RESERVADO', 6);
INSERT INTO public.reserva_ambiente VALUES (4, '2026-12-04', 1, 3, 'FINALIZADO', 8);
INSERT INTO public.reserva_ambiente VALUES (5, '2026-12-10', 3, 4, 'RESERVADO', 1);
INSERT INTO public.reserva_ambiente VALUES (6, '2026-12-11', 8, 6, 'RESERVADO', 4);
INSERT INTO public.reserva_ambiente VALUES (7, '2026-12-12', 12, 8, 'RESERVADO', 5);
INSERT INTO public.reserva_ambiente VALUES (8, '2026-12-06', 1, 3, 'CANCELADO', 2);
INSERT INTO public.reserva_ambiente VALUES (9, '2026-12-11', 1, 3, 'RESERVADO', 3);
INSERT INTO public.reserva_ambiente VALUES (10, '2026-12-12', 1, 3, 'RESERVADO', 3);
INSERT INTO public.reserva_ambiente VALUES (11, '2026-12-14', 1, 3, 'RESERVADO', 3);
INSERT INTO public.reserva_ambiente VALUES (12, '2026-12-17', 1, 3, 'RESERVADO', 3);
INSERT INTO public.reserva_ambiente VALUES (13, '2026-12-21', 1, 3, 'RESERVADO', 3);


--
-- Data for Name: restauraciones_respaldo; Type: TABLE DATA; Schema: public; Owner: -
--



--
-- Data for Name: rol_modulo; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.rol_modulo VALUES (1, 1);
INSERT INTO public.rol_modulo VALUES (1, 2);
INSERT INTO public.rol_modulo VALUES (1, 3);
INSERT INTO public.rol_modulo VALUES (1, 4);
INSERT INTO public.rol_modulo VALUES (1, 5);
INSERT INTO public.rol_modulo VALUES (1, 6);
INSERT INTO public.rol_modulo VALUES (1, 7);
INSERT INTO public.rol_modulo VALUES (1, 8);
INSERT INTO public.rol_modulo VALUES (1, 9);
INSERT INTO public.rol_modulo VALUES (1, 10);
INSERT INTO public.rol_modulo VALUES (1, 11);
INSERT INTO public.rol_modulo VALUES (1, 12);
INSERT INTO public.rol_modulo VALUES (1, 13);
INSERT INTO public.rol_modulo VALUES (1, 14);
INSERT INTO public.rol_modulo VALUES (1, 15);
INSERT INTO public.rol_modulo VALUES (2, 3);
INSERT INTO public.rol_modulo VALUES (2, 4);
INSERT INTO public.rol_modulo VALUES (2, 6);
INSERT INTO public.rol_modulo VALUES (2, 11);
INSERT INTO public.rol_modulo VALUES (2, 9);
INSERT INTO public.rol_modulo VALUES (2, 10);
INSERT INTO public.rol_modulo VALUES (2, 12);
INSERT INTO public.rol_modulo VALUES (2, 13);
INSERT INTO public.rol_modulo VALUES (2, 14);
INSERT INTO public.rol_modulo VALUES (2, 15);
INSERT INTO public.rol_modulo VALUES (3, 8);
INSERT INTO public.rol_modulo VALUES (3, 9);
INSERT INTO public.rol_modulo VALUES (3, 10);
INSERT INTO public.rol_modulo VALUES (4, 1);
INSERT INTO public.rol_modulo VALUES (4, 2);
INSERT INTO public.rol_modulo VALUES (4, 3);
INSERT INTO public.rol_modulo VALUES (4, 4);
INSERT INTO public.rol_modulo VALUES (4, 5);
INSERT INTO public.rol_modulo VALUES (4, 6);
INSERT INTO public.rol_modulo VALUES (4, 7);
INSERT INTO public.rol_modulo VALUES (4, 8);
INSERT INTO public.rol_modulo VALUES (4, 9);
INSERT INTO public.rol_modulo VALUES (4, 10);
INSERT INTO public.rol_modulo VALUES (4, 11);
INSERT INTO public.rol_modulo VALUES (4, 12);
INSERT INTO public.rol_modulo VALUES (4, 13);
INSERT INTO public.rol_modulo VALUES (4, 14);
INSERT INTO public.rol_modulo VALUES (4, 15);
INSERT INTO public.rol_modulo VALUES (5, 7);


--
-- Data for Name: rol_permiso; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.rol_permiso VALUES (1, 1);
INSERT INTO public.rol_permiso VALUES (1, 2);
INSERT INTO public.rol_permiso VALUES (1, 3);
INSERT INTO public.rol_permiso VALUES (1, 4);
INSERT INTO public.rol_permiso VALUES (1, 5);
INSERT INTO public.rol_permiso VALUES (1, 6);
INSERT INTO public.rol_permiso VALUES (1, 7);
INSERT INTO public.rol_permiso VALUES (1, 8);
INSERT INTO public.rol_permiso VALUES (1, 9);
INSERT INTO public.rol_permiso VALUES (1, 10);
INSERT INTO public.rol_permiso VALUES (1, 11);
INSERT INTO public.rol_permiso VALUES (1, 12);
INSERT INTO public.rol_permiso VALUES (1, 13);
INSERT INTO public.rol_permiso VALUES (1, 14);
INSERT INTO public.rol_permiso VALUES (1, 15);
INSERT INTO public.rol_permiso VALUES (1, 16);
INSERT INTO public.rol_permiso VALUES (1, 17);
INSERT INTO public.rol_permiso VALUES (1, 18);
INSERT INTO public.rol_permiso VALUES (1, 19);
INSERT INTO public.rol_permiso VALUES (1, 20);
INSERT INTO public.rol_permiso VALUES (1, 21);
INSERT INTO public.rol_permiso VALUES (1, 22);
INSERT INTO public.rol_permiso VALUES (1, 23);
INSERT INTO public.rol_permiso VALUES (1, 24);
INSERT INTO public.rol_permiso VALUES (1, 25);
INSERT INTO public.rol_permiso VALUES (1, 26);
INSERT INTO public.rol_permiso VALUES (1, 27);
INSERT INTO public.rol_permiso VALUES (1, 28);
INSERT INTO public.rol_permiso VALUES (1, 29);
INSERT INTO public.rol_permiso VALUES (1, 30);
INSERT INTO public.rol_permiso VALUES (1, 31);
INSERT INTO public.rol_permiso VALUES (1, 32);
INSERT INTO public.rol_permiso VALUES (1, 33);
INSERT INTO public.rol_permiso VALUES (1, 34);
INSERT INTO public.rol_permiso VALUES (1, 35);
INSERT INTO public.rol_permiso VALUES (1, 36);
INSERT INTO public.rol_permiso VALUES (1, 37);
INSERT INTO public.rol_permiso VALUES (1, 38);
INSERT INTO public.rol_permiso VALUES (1, 39);
INSERT INTO public.rol_permiso VALUES (1, 40);
INSERT INTO public.rol_permiso VALUES (2, 9);
INSERT INTO public.rol_permiso VALUES (2, 10);
INSERT INTO public.rol_permiso VALUES (2, 11);
INSERT INTO public.rol_permiso VALUES (2, 12);
INSERT INTO public.rol_permiso VALUES (2, 13);
INSERT INTO public.rol_permiso VALUES (2, 14);
INSERT INTO public.rol_permiso VALUES (2, 15);
INSERT INTO public.rol_permiso VALUES (2, 17);
INSERT INTO public.rol_permiso VALUES (2, 19);
INSERT INTO public.rol_permiso VALUES (2, 20);
INSERT INTO public.rol_permiso VALUES (2, 29);
INSERT INTO public.rol_permiso VALUES (2, 30);
INSERT INTO public.rol_permiso VALUES (2, 31);
INSERT INTO public.rol_permiso VALUES (2, 32);
INSERT INTO public.rol_permiso VALUES (2, 33);
INSERT INTO public.rol_permiso VALUES (2, 26);
INSERT INTO public.rol_permiso VALUES (2, 27);
INSERT INTO public.rol_permiso VALUES (2, 36);
INSERT INTO public.rol_permiso VALUES (2, 37);
INSERT INTO public.rol_permiso VALUES (2, 38);
INSERT INTO public.rol_permiso VALUES (2, 39);
INSERT INTO public.rol_permiso VALUES (2, 40);
INSERT INTO public.rol_permiso VALUES (3, 23);
INSERT INTO public.rol_permiso VALUES (3, 24);
INSERT INTO public.rol_permiso VALUES (3, 25);
INSERT INTO public.rol_permiso VALUES (3, 26);
INSERT INTO public.rol_permiso VALUES (3, 27);
INSERT INTO public.rol_permiso VALUES (3, 28);
INSERT INTO public.rol_permiso VALUES (4, 1);
INSERT INTO public.rol_permiso VALUES (4, 2);
INSERT INTO public.rol_permiso VALUES (4, 3);
INSERT INTO public.rol_permiso VALUES (4, 4);
INSERT INTO public.rol_permiso VALUES (4, 5);
INSERT INTO public.rol_permiso VALUES (4, 6);
INSERT INTO public.rol_permiso VALUES (4, 7);
INSERT INTO public.rol_permiso VALUES (4, 8);
INSERT INTO public.rol_permiso VALUES (4, 9);
INSERT INTO public.rol_permiso VALUES (4, 10);
INSERT INTO public.rol_permiso VALUES (4, 11);
INSERT INTO public.rol_permiso VALUES (4, 12);
INSERT INTO public.rol_permiso VALUES (4, 13);
INSERT INTO public.rol_permiso VALUES (4, 14);
INSERT INTO public.rol_permiso VALUES (4, 15);
INSERT INTO public.rol_permiso VALUES (4, 16);
INSERT INTO public.rol_permiso VALUES (4, 17);
INSERT INTO public.rol_permiso VALUES (4, 18);
INSERT INTO public.rol_permiso VALUES (4, 19);
INSERT INTO public.rol_permiso VALUES (4, 20);
INSERT INTO public.rol_permiso VALUES (4, 21);
INSERT INTO public.rol_permiso VALUES (4, 22);
INSERT INTO public.rol_permiso VALUES (4, 23);
INSERT INTO public.rol_permiso VALUES (4, 24);
INSERT INTO public.rol_permiso VALUES (4, 25);
INSERT INTO public.rol_permiso VALUES (4, 26);
INSERT INTO public.rol_permiso VALUES (4, 27);
INSERT INTO public.rol_permiso VALUES (4, 28);
INSERT INTO public.rol_permiso VALUES (4, 29);
INSERT INTO public.rol_permiso VALUES (4, 30);
INSERT INTO public.rol_permiso VALUES (4, 31);
INSERT INTO public.rol_permiso VALUES (4, 32);
INSERT INTO public.rol_permiso VALUES (4, 33);
INSERT INTO public.rol_permiso VALUES (4, 34);
INSERT INTO public.rol_permiso VALUES (4, 35);
INSERT INTO public.rol_permiso VALUES (4, 36);
INSERT INTO public.rol_permiso VALUES (4, 37);
INSERT INTO public.rol_permiso VALUES (4, 38);
INSERT INTO public.rol_permiso VALUES (4, 39);
INSERT INTO public.rol_permiso VALUES (4, 40);
INSERT INTO public.rol_permiso VALUES (5, 21);
INSERT INTO public.rol_permiso VALUES (5, 22);


--
-- Data for Name: roles; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.roles VALUES (1, 'Administrador Total', 'Control total del sistema ExaControl UMSS', false, NULL);
INSERT INTO public.roles VALUES (2, 'Docente', 'Docente universitario con acceso a sus propios exámenes', true, NULL);
INSERT INTO public.roles VALUES (3, 'Personal de control', 'Personal de control de ingreso en exámenes', true, NULL);
INSERT INTO public.roles VALUES (4, 'Administrador', 'Gestión operativa del sistema ExaControl', true, NULL);
INSERT INTO public.roles VALUES (5, 'Estudiante', 'Acceso al portal estudiantil', true, NULL);


--
-- Data for Name: tipo_aula; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.tipo_aula VALUES (1, 'Aula');
INSERT INTO public.tipo_aula VALUES (2, 'Laboratorio');
INSERT INTO public.tipo_aula VALUES (3, 'Auditorio');
INSERT INTO public.tipo_aula VALUES (4, 'Sala de conferencias');


--
-- Data for Name: token_recuperacion; Type: TABLE DATA; Schema: public; Owner: -
--



--
-- Data for Name: usuario_alcance; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.usuario_alcance VALUES (1, 3, 1, 1, NULL);
INSERT INTO public.usuario_alcance VALUES (2, 3, 1, 2, NULL);
INSERT INTO public.usuario_alcance VALUES (3, 4, 1, 1, NULL);
INSERT INTO public.usuario_alcance VALUES (4, 5, 1, 1, NULL);
INSERT INTO public.usuario_alcance VALUES (5, 5, 1, 2, NULL);
INSERT INTO public.usuario_alcance VALUES (6, 6, 1, 1, NULL);
INSERT INTO public.usuario_alcance VALUES (7, 7, 1, 2, NULL);
INSERT INTO public.usuario_alcance VALUES (8, 8, 2, 6, NULL);
INSERT INTO public.usuario_alcance VALUES (9, 9, 2, 7, NULL);
INSERT INTO public.usuario_alcance VALUES (10, 9, 2, 8, NULL);
INSERT INTO public.usuario_alcance VALUES (11, 10, 3, 10, NULL);
INSERT INTO public.usuario_alcance VALUES (12, 11, 4, 13, NULL);


--
-- Data for Name: usuario_rol; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.usuario_rol VALUES (1, 1);
INSERT INTO public.usuario_rol VALUES (2, 3);
INSERT INTO public.usuario_rol VALUES (3, 2);
INSERT INTO public.usuario_rol VALUES (4, 2);
INSERT INTO public.usuario_rol VALUES (5, 2);
INSERT INTO public.usuario_rol VALUES (6, 2);
INSERT INTO public.usuario_rol VALUES (7, 2);
INSERT INTO public.usuario_rol VALUES (8, 2);
INSERT INTO public.usuario_rol VALUES (9, 2);
INSERT INTO public.usuario_rol VALUES (10, 2);
INSERT INTO public.usuario_rol VALUES (11, 2);
INSERT INTO public.usuario_rol VALUES (12, 5);
INSERT INTO public.usuario_rol VALUES (13, 5);
INSERT INTO public.usuario_rol VALUES (14, 5);
INSERT INTO public.usuario_rol VALUES (15, 5);
INSERT INTO public.usuario_rol VALUES (16, 5);
INSERT INTO public.usuario_rol VALUES (17, 5);
INSERT INTO public.usuario_rol VALUES (18, 5);
INSERT INTO public.usuario_rol VALUES (19, 5);
INSERT INTO public.usuario_rol VALUES (20, 5);
INSERT INTO public.usuario_rol VALUES (21, 5);
INSERT INTO public.usuario_rol VALUES (22, 5);
INSERT INTO public.usuario_rol VALUES (23, 5);
INSERT INTO public.usuario_rol VALUES (24, 5);
INSERT INTO public.usuario_rol VALUES (25, 5);
INSERT INTO public.usuario_rol VALUES (26, 5);
INSERT INTO public.usuario_rol VALUES (27, 5);
INSERT INTO public.usuario_rol VALUES (28, 5);
INSERT INTO public.usuario_rol VALUES (29, 5);
INSERT INTO public.usuario_rol VALUES (30, 5);
INSERT INTO public.usuario_rol VALUES (31, 5);
INSERT INTO public.usuario_rol VALUES (32, 5);
INSERT INTO public.usuario_rol VALUES (33, 5);
INSERT INTO public.usuario_rol VALUES (34, 5);
INSERT INTO public.usuario_rol VALUES (35, 5);
INSERT INTO public.usuario_rol VALUES (36, 5);
INSERT INTO public.usuario_rol VALUES (37, 5);
INSERT INTO public.usuario_rol VALUES (38, 5);
INSERT INTO public.usuario_rol VALUES (39, 5);
INSERT INTO public.usuario_rol VALUES (17, 3);
INSERT INTO public.usuario_rol VALUES (18, 3);
INSERT INTO public.usuario_rol VALUES (21, 3);
INSERT INTO public.usuario_rol VALUES (23, 3);
INSERT INTO public.usuario_rol VALUES (27, 3);
INSERT INTO public.usuario_rol VALUES (28, 3);


--
-- Data for Name: usuarios; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.usuarios VALUES (1, 'Admin', 'admin@exacontrol.com', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'ExaControl', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (2, 'Juan', 'j.perez@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Perez Condori', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (3, 'Vladimir', 'vl.costas@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Costas Cuba', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (4, 'Miriam', 'mi.morales@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Morales Serrudo', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (5, 'Edgar', 'ed.flores@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Flores Tola', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (6, 'Rosario', 'ro.arteaga@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Arteaga Uzquiano', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (7, 'Carlos', 'ca.penaranda@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Peñaranda Flores', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (8, 'Patricia', 'pa.burgoa@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Burgoa Tarifa', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (9, 'Marco', 'ma.quiroga@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Quiroga Villanueva', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (10, 'Ana', 'an.sejas@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Sejas Mendivil', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (11, 'Ramiro', 'ra.zapata@umss.edu.bo', '$2b$10$X8Pttzda6AaUDVZMGxnpguGT1pto7Ypu7kUht67jnZeKVbk1sjVg2', 'Zapata Arce', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (12, 'Alejandro', '201901234@est.umss.edu.bo', '$2b$10$mcgX1zdt/N5EqLXJggHLKeGuTLwVcrbk/Lh6zlGoPXpuwccWOrY3G', 'Mamani Quispe', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (13, 'Gabriela', '201901235@est.umss.edu.bo', '$2b$10$WGGShq2O1RcNrCUR72T13elnhusixh6omROEBc2jo2ubCgqMM4Qzq', 'Torrez Balderrama', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (14, 'Diego', '201901236@est.umss.edu.bo', '$2b$10$8MoAlUgS9kSbuS95a0SVGOmgOM./Ib.ElnH3nmfA76hKqB58/wpka', 'Camacho Vargas', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (15, 'Valeria', '201901237@est.umss.edu.bo', '$2b$10$3m/LhyOnLGpU811ZAE2.He9tzHEehfsytgciGuq1opKkXGAuo7KTe', 'Rojas Quiroga', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (16, 'Rodrigo', '201901238@est.umss.edu.bo', '$2b$10$IxV9zl4uPHiUq.M1v9lfuuSVAM54bmrcX0jslgTV6KJIXl/ynX27G', 'Soto Villarroel', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (17, 'Luciana', '202001001@est.umss.edu.bo', '$2b$10$XCtAZMWCxl/XYbVFx/YqMe/ONLPrstZVcCqklug8sl0v6fD9xN9uO', 'Pedraza Montano', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (18, 'Fernando', '202001002@est.umss.edu.bo', '$2b$10$EEBoefl/3uw9zEmhAdURyuO9jCRczmjgShN.t.6A90SM2UkgviLkq', 'Aguilar Rivas', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (19, 'Daniela', '202001003@est.umss.edu.bo', '$2b$10$Bb2rHdIAL2nFWuTHtBjNiu6B1OmX6VA1pb5qIfIr2y8fx.bYZdCeu', 'Cruz Herrera', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (20, 'Andres', '202001004@est.umss.edu.bo', '$2b$10$.oPGihBGFUAHbJrKH3UJveKx/C1o6RHp11ZQa8F/CYJlqDyQ9wH7q', 'Lima Bernal', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (21, 'Camila', '202001005@est.umss.edu.bo', '$2b$10$K/n2h3rHhdsoJcf2isUyqeH6MgocCNKNa9v4UWdi3OXIWUJoWH93C', 'Flores Gutierrez', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (22, 'Sebastian', '202101010@est.umss.edu.bo', '$2b$10$RZa1tX9jTBYeHkFztx858u4AMLgTmjH72Rq7L60VNpX/WipHgwtzW', 'Vargas Orellana', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (23, 'Natalia', '202101011@est.umss.edu.bo', '$2b$10$Bu20XkThzewNJlXRO.w0quzCztgaaQ/yREuSR9tmN6JfrkUdOiWoy', 'Quispe Calle', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (24, 'Josue', '202101012@est.umss.edu.bo', '$2b$10$1Mno0iVFRJiILE8mMwgbm.HEgofCAdSFjm6MrlOZq9EHbmZ36UyZe', 'Medina Salinas', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (25, 'Andrea', '202101013@est.umss.edu.bo', '$2b$10$Dkt5DwoKZMOdcKz3NAs6TOuK1UGRIur/j6V9r.nVGI1WMf07cZ6v2', 'Heredia Ponce', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (26, 'Pablo', '202101014@est.umss.edu.bo', '$2b$10$3TVhZOSQGSzCsmhwMCOz/uBNRLOWspI3RI0psRdCrIvzHkksJO6U.', 'Gutierrez Chavez', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (27, 'Javier', '202001050@est.umss.edu.bo', '$2b$10$cawdXHSDRc/U4blJ3yEeiuHz9cR3t3kT9qgFomdLUKeDpGBfyw4Qq', 'Mendoza Teran', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (28, 'Sofia', '202001051@est.umss.edu.bo', '$2b$10$vL8Tjscq.Nl3/1kmqOYTDOz2YQ2aPfGzK8L2iLQkLEOMZPcvsLj9y', 'Alvarado Coca', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (29, 'Miguel', '202001052@est.umss.edu.bo', '$2b$10$jayWTMYOiO3zWEV1xfTiA.HbzgGYsA/vHWpfperJpcD9jze5Km0xa', 'Vasquez Fuentes', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (30, 'Isabella', '202001053@est.umss.edu.bo', '$2b$10$s6Y7.cCLvsaA50pHATO9oOehJGpoKthWbxARDoAfOklXeX3Y7ycxm', 'Pardo Daza', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (31, 'Emilio', '202001054@est.umss.edu.bo', '$2b$10$KdL.6i.CbaX2J.MZ9jBzHusTp4dD2h8oBfzLEcleK93P.K139u5sK', 'Romero Bejarano', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (32, 'Valentina', '202000100@est.umss.edu.bo', '$2b$10$LQACIpNfsxJhaMa/4K5MPOJWjqxJtF9Zhxwieg0nqnt5JW2TrrYYO', 'Sandoval Rada', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (33, 'Nicolas', '202000101@est.umss.edu.bo', '$2b$10$wC35oEeS3hNbuEOwVdKep.Hvgt.XvtI9YDH1cXFmSnryTZTSepSf2', 'Vega Mostacedo', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (34, 'Mariana', '202000102@est.umss.edu.bo', '$2b$10$QU174QLaZJa81YYV9dHAj.Im9GYtZBmEo97EtvnkbmQnfnntG50Mi', 'Ibanez Cortez', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (35, 'Claudio', '202000103@est.umss.edu.bo', '$2b$10$4922/H4eYBB1LLS9v23Nou2Hktk3oKOI6tZOKDDuQLsOr6OoHvQIS', 'Ramos Antelo', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (36, 'Paulina', '202000104@est.umss.edu.bo', '$2b$10$r28XsK/GnOxl5OPFqoXp2eOADVTWBT9lhoXuehyw4YLJ6veN37FDK', 'Cespedes Arana', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (37, 'Elena', '202100200@est.umss.edu.bo', '$2b$10$XdB6vBIw4f.EBXYuoDO6Zu/v7Ji6DLAW7c3ggT5kdrTce3MV.J80S', 'Morales Vargas', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (38, 'Marcos', '202100201@est.umss.edu.bo', '$2b$10$SeG1crkw8YSlwxowSEXfouH0gmMWZUTvKT0lxBsVrjMH0G9fSYy/O', 'Ortiz Villalobos', NULL, NULL, NULL, false, true);
INSERT INTO public.usuarios VALUES (39, 'Cindy', '202100202@est.umss.edu.bo', '$2b$10$WxD/sym2QfjVayxvR/7wOe4rrlk6eJK9YIrItldRcb8q/u4o8itHW', 'Cabrera Soliz', NULL, NULL, NULL, false, true);


--
-- Name: ambientes_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.ambientes_id_seq', 20, true);


--
-- Name: archivo_registros_hu21_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.archivo_registros_hu21_id_seq', 1, false);


--
-- Name: bitacora_auditoria_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.bitacora_auditoria_id_seq', 659, true);


--
-- Name: cargas_estudiantes_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.cargas_estudiantes_id_seq', 1, true);


--
-- Name: carreras_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.carreras_id_seq', 15, true);


--
-- Name: codigos_qr_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.codigos_qr_id_seq', 2, true);


--
-- Name: docente_colaborador_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.docente_colaborador_id_seq', 11, true);


--
-- Name: estudiantes_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.estudiantes_id_seq', 28, true);


--
-- Name: examen_controlador_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.examen_controlador_id_seq', 4, true);


--
-- Name: examenes_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.examenes_id_seq', 8, true);


--
-- Name: expulsion_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.expulsion_id_seq', 1, false);


--
-- Name: facultades_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.facultades_id_seq', 5, true);


--
-- Name: fotos_estudiante_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.fotos_estudiante_id_seq', 1, false);


--
-- Name: horario_fijo_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.horario_fijo_id_seq', 10, true);


--
-- Name: incidencia_ingreso_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.incidencia_ingreso_id_seq', 5, true);


--
-- Name: ingresos_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.ingresos_id_seq', 1, false);


--
-- Name: materias_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.materias_id_seq', 81, true);


--
-- Name: modulos_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.modulos_id_seq', 15, true);


--
-- Name: permisos_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.permisos_id_seq', 40, true);


--
-- Name: reserva_ambiente_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.reserva_ambiente_id_seq', 13, true);


--
-- Name: restauraciones_respaldo_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.restauraciones_respaldo_id_seq', 1, false);


--
-- Name: roles_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.roles_id_seq', 5, true);


--
-- Name: tipo_aula_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.tipo_aula_id_seq', 4, true);


--
-- Name: token_recuperacion_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.token_recuperacion_id_seq', 1, false);


--
-- Name: usuario_alcance_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.usuario_alcance_id_seq', 12, true);


--
-- Name: usuarios_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.usuarios_id_seq', 39, true);


--
-- Name: _prisma_migrations _prisma_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public._prisma_migrations
    ADD CONSTRAINT _prisma_migrations_pkey PRIMARY KEY (id);


--
-- Name: ambientes ambientes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ambientes
    ADD CONSTRAINT ambientes_pkey PRIMARY KEY (id);


--
-- Name: archivo_registros_hu21 archivo_registros_hu21_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.archivo_registros_hu21
    ADD CONSTRAINT archivo_registros_hu21_pkey PRIMARY KEY (id);


--
-- Name: bitacora_auditoria bitacora_auditoria_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.bitacora_auditoria
    ADD CONSTRAINT bitacora_auditoria_pkey PRIMARY KEY (id);


--
-- Name: cargas_estudiantes cargas_estudiantes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cargas_estudiantes
    ADD CONSTRAINT cargas_estudiantes_pkey PRIMARY KEY (id);


--
-- Name: carrera_materia carrera_materia_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carrera_materia
    ADD CONSTRAINT carrera_materia_pkey PRIMARY KEY (id_carrera, id_materia);


--
-- Name: carreras carreras_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carreras
    ADD CONSTRAINT carreras_pkey PRIMARY KEY (id);


--
-- Name: codigos_qr codigos_qr_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.codigos_qr
    ADD CONSTRAINT codigos_qr_pkey PRIMARY KEY (id);


--
-- Name: docente_colaborador docente_colaborador_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.docente_colaborador
    ADD CONSTRAINT docente_colaborador_pkey PRIMARY KEY (id);


--
-- Name: ejecuciones_respaldo ejecuciones_respaldo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ejecuciones_respaldo
    ADD CONSTRAINT ejecuciones_respaldo_pkey PRIMARY KEY (fecha_hora, archivo);


--
-- Name: estudiantes estudiantes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.estudiantes
    ADD CONSTRAINT estudiantes_pkey PRIMARY KEY (id);


--
-- Name: examen_carrera_materia examen_carrera_materia_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_carrera_materia
    ADD CONSTRAINT examen_carrera_materia_pkey PRIMARY KEY (id_examen, id_carrera, id_materia);


--
-- Name: examen_controlador examen_controlador_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_controlador
    ADD CONSTRAINT examen_controlador_pkey PRIMARY KEY (id);


--
-- Name: examen_estudiante examen_estudiante_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_estudiante
    ADD CONSTRAINT examen_estudiante_pkey PRIMARY KEY (id_estudiante, id_examen);


--
-- Name: examenes examenes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examenes
    ADD CONSTRAINT examenes_pkey PRIMARY KEY (id);


--
-- Name: expulsion expulsion_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.expulsion
    ADD CONSTRAINT expulsion_pkey PRIMARY KEY (id);


--
-- Name: facultades facultades_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.facultades
    ADD CONSTRAINT facultades_pkey PRIMARY KEY (id);


--
-- Name: fotos_estudiante fotos_estudiante_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fotos_estudiante
    ADD CONSTRAINT fotos_estudiante_pkey PRIMARY KEY (id);


--
-- Name: horario_fijo horario_fijo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.horario_fijo
    ADD CONSTRAINT horario_fijo_pkey PRIMARY KEY (id);


--
-- Name: incidencia_ingreso incidencia_ingreso_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.incidencia_ingreso
    ADD CONSTRAINT incidencia_ingreso_pkey PRIMARY KEY (id);


--
-- Name: ingresos ingresos_estudiante_id_examen_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ingresos
    ADD CONSTRAINT ingresos_estudiante_id_examen_id_key UNIQUE (estudiante_id, examen_id);


--
-- Name: ingresos ingresos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ingresos
    ADD CONSTRAINT ingresos_pkey PRIMARY KEY (id);


--
-- Name: materias materias_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.materias
    ADD CONSTRAINT materias_pkey PRIMARY KEY (id);


--
-- Name: modulos modulos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.modulos
    ADD CONSTRAINT modulos_pkey PRIMARY KEY (id);


--
-- Name: permisos permisos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permisos
    ADD CONSTRAINT permisos_pkey PRIMARY KEY (id);


--
-- Name: programacion_respaldos programacion_respaldos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.programacion_respaldos
    ADD CONSTRAINT programacion_respaldos_pkey PRIMARY KEY (id);


--
-- Name: reserva_ambiente reserva_ambiente_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reserva_ambiente
    ADD CONSTRAINT reserva_ambiente_pkey PRIMARY KEY (id);


--
-- Name: restauraciones_respaldo restauraciones_respaldo_fecha_respaldo_archivo_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restauraciones_respaldo
    ADD CONSTRAINT restauraciones_respaldo_fecha_respaldo_archivo_key UNIQUE (fecha_respaldo, archivo);


--
-- Name: restauraciones_respaldo restauraciones_respaldo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restauraciones_respaldo
    ADD CONSTRAINT restauraciones_respaldo_pkey PRIMARY KEY (id);


--
-- Name: rol_modulo rol_modulo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rol_modulo
    ADD CONSTRAINT rol_modulo_pkey PRIMARY KEY (rol_id, modulo_id);


--
-- Name: rol_permiso rol_permiso_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rol_permiso
    ADD CONSTRAINT rol_permiso_pkey PRIMARY KEY (rol_id, permiso_id);


--
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (id);


--
-- Name: tipo_aula tipo_aula_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tipo_aula
    ADD CONSTRAINT tipo_aula_pkey PRIMARY KEY (id);


--
-- Name: token_recuperacion token_recuperacion_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.token_recuperacion
    ADD CONSTRAINT token_recuperacion_pkey PRIMARY KEY (id);


--
-- Name: usuario_alcance usuario_alcance_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_alcance
    ADD CONSTRAINT usuario_alcance_pkey PRIMARY KEY (id);


--
-- Name: usuario_rol usuario_rol_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_rol
    ADD CONSTRAINT usuario_rol_pkey PRIMARY KEY (usuario_id, rol_id);


--
-- Name: usuarios usuarios_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuarios
    ADD CONSTRAINT usuarios_pkey PRIMARY KEY (id);


--
-- Name: archivo_registros_hu21_clave_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX archivo_registros_hu21_clave_idx ON public.archivo_registros_hu21 USING gin (registro_clave);


--
-- Name: archivo_registros_hu21_tabla_fecha_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX archivo_registros_hu21_tabla_fecha_idx ON public.archivo_registros_hu21 USING btree (tabla_origen, fecha_hora);


--
-- Name: bitacora_auditoria_accion_fecha_hora_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX bitacora_auditoria_accion_fecha_hora_idx ON public.bitacora_auditoria USING btree (accion, fecha_hora);


--
-- Name: bitacora_auditoria_fecha_hora_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX bitacora_auditoria_fecha_hora_id_idx ON public.bitacora_auditoria USING btree (fecha_hora, id);


--
-- Name: bitacora_auditoria_tabla_afectada_fecha_hora_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX bitacora_auditoria_tabla_afectada_fecha_hora_idx ON public.bitacora_auditoria USING btree (tabla_afectada, fecha_hora);


--
-- Name: bitacora_auditoria_usuario_id_fecha_hora_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX bitacora_auditoria_usuario_id_fecha_hora_idx ON public.bitacora_auditoria USING btree (usuario_id, fecha_hora);


--
-- Name: codigos_qr_estudiante_id_examen_id_tipo_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX codigos_qr_estudiante_id_examen_id_tipo_idx ON public.codigos_qr USING btree (estudiante_id, examen_id, tipo);


--
-- Name: codigos_qr_token_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX codigos_qr_token_key ON public.codigos_qr USING btree (token);


--
-- Name: estudiantes_cod_sis_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX estudiantes_cod_sis_key ON public.estudiantes USING btree (cod_sis);


--
-- Name: estudiantes_usuario_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX estudiantes_usuario_id_key ON public.estudiantes USING btree (usuario_id);


--
-- Name: examen_controlador_id_examen_id_colaborador_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX examen_controlador_id_examen_id_colaborador_key ON public.examen_controlador USING btree (id_examen, id_colaborador);


--
-- Name: examenes_reserva_activa_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX examenes_reserva_activa_key ON public.examenes USING btree ("id_reservaAmbiente") WHERE (estado <> 'CANCELADO'::public."EstadoExamen");


--
-- Name: expulsion_examen_id_estudiante_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX expulsion_examen_id_estudiante_id_key ON public.expulsion USING btree (examen_id, estudiante_id);


--
-- Name: expulsion_examen_id_fecha_hora_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX expulsion_examen_id_fecha_hora_idx ON public.expulsion USING btree (examen_id, fecha_hora DESC);


--
-- Name: facultades_nombre_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX facultades_nombre_key ON public.facultades USING btree (nombre);


--
-- Name: fotos_estudiante_estudiante_id_estado_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX fotos_estudiante_estudiante_id_estado_idx ON public.fotos_estudiante USING btree (estudiante_id, estado);


--
-- Name: incidencia_ingreso_cliente_sync_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX incidencia_ingreso_cliente_sync_id_key ON public.incidencia_ingreso USING btree (cliente_sync_id);


--
-- Name: incidencia_ingreso_examen_id_tipo_incidencia_fecha_hora_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX incidencia_ingreso_examen_id_tipo_incidencia_fecha_hora_idx ON public.incidencia_ingreso USING btree (id_examen, tipo_incidencia, fecha_hora);


--
-- Name: ingresos_cliente_sync_id_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ingresos_cliente_sync_id_key ON public.ingresos USING btree (cliente_sync_id);


--
-- Name: ingresos_examen_id_fecha_hora_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX ingresos_examen_id_fecha_hora_idx ON public.ingresos USING btree (examen_id, fecha_hora);


--
-- Name: modulos_nombre_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX modulos_nombre_key ON public.modulos USING btree (nombre);


--
-- Name: permisos_clave_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX permisos_clave_key ON public.permisos USING btree (clave);


--
-- Name: roles_nombre_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX roles_nombre_key ON public.roles USING btree (nombre);


--
-- Name: token_recuperacion_token_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX token_recuperacion_token_key ON public.token_recuperacion USING btree (token);


--
-- Name: usuarios_email_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX usuarios_email_key ON public.usuarios USING btree (email);


--
-- Name: bitacora_auditoria auditoria_preparar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER auditoria_preparar BEFORE INSERT ON public.bitacora_auditoria FOR EACH ROW EXECUTE FUNCTION public.auditoria_preparar_evento();


--
-- Name: bitacora_auditoria auditoria_proteger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER auditoria_proteger BEFORE DELETE OR UPDATE ON public.bitacora_auditoria FOR EACH ROW EXECUTE FUNCTION public.auditoria_inmutable();


--
-- Name: bitacora_auditoria auditoria_proteger_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER auditoria_proteger_truncate BEFORE TRUNCATE ON public.bitacora_auditoria FOR EACH STATEMENT EXECUTE FUNCTION public.auditoria_inmutable();


--
-- Name: archivo_registros_hu21 hu21_archivo_inmutable; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_archivo_inmutable BEFORE DELETE OR UPDATE ON public.archivo_registros_hu21 FOR EACH ROW EXECUTE FUNCTION public.auditoria_inmutable();


--
-- Name: archivo_registros_hu21 hu21_archivo_no_truncate; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_archivo_no_truncate BEFORE TRUNCATE ON public.archivo_registros_hu21 FOR EACH STATEMENT EXECUTE FUNCTION public.auditoria_inmutable();


--
-- Name: ambientes hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.ambientes FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: cargas_estudiantes hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.cargas_estudiantes FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: carrera_materia hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.carrera_materia FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: carreras hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.carreras FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: codigos_qr hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.codigos_qr FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: docente_colaborador hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.docente_colaborador FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: estudiantes hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.estudiantes FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: examen_carrera_materia hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.examen_carrera_materia FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: examen_controlador hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.examen_controlador FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: examen_estudiante hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.examen_estudiante FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: examenes hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE CONSTRAINT TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.examenes DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: facultades hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.facultades FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: fotos_estudiante hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.fotos_estudiante FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: horario_fijo hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.horario_fijo FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: incidencia_ingreso hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.incidencia_ingreso FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: ingresos hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.ingresos FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: materias hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.materias FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: modulos hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.modulos FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: permisos hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.permisos FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: reserva_ambiente hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.reserva_ambiente FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: rol_modulo hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.rol_modulo FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: rol_permiso hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.rol_permiso FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: roles hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.roles FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: tipo_aula hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.tipo_aula FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: usuario_alcance hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.usuario_alcance FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: usuario_rol hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.usuario_rol FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: usuarios hu21_auditar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_auditar AFTER INSERT OR DELETE OR UPDATE ON public.usuarios FOR EACH ROW EXECUTE FUNCTION public.auditoria_registrar_cambio();


--
-- Name: ambientes hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.ambientes FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: carrera_materia hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.carrera_materia FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: carreras hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.carreras FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: examen_carrera_materia hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.examen_carrera_materia FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: examen_controlador hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.examen_controlador FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: examen_estudiante hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.examen_estudiante FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: examenes hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.examenes FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: expulsion hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.expulsion FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: facultades hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.facultades FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: horario_fijo hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.horario_fijo FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: ingresos hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.ingresos FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: materias hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.materias FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: modulos hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.modulos FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: permisos hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.permisos FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: rol_modulo hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.rol_modulo FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: rol_permiso hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.rol_permiso FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: tipo_aula hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.tipo_aula FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: usuario_alcance hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.usuario_alcance FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: usuario_rol hu21_conservar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER hu21_conservar BEFORE DELETE ON public.usuario_rol FOR EACH ROW EXECUTE FUNCTION public.hu21_archivar_registro();


--
-- Name: ambientes ambientes_id_facultad_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ambientes
    ADD CONSTRAINT ambientes_id_facultad_fkey FOREIGN KEY (id_facultad) REFERENCES public.facultades(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: ambientes ambientes_id_tipoAula_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ambientes
    ADD CONSTRAINT "ambientes_id_tipoAula_fkey" FOREIGN KEY ("id_tipoAula") REFERENCES public.tipo_aula(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: cargas_estudiantes cargas_estudiantes_cargado_por_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cargas_estudiantes
    ADD CONSTRAINT cargas_estudiantes_cargado_por_fkey FOREIGN KEY (cargado_por) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: carrera_materia carrera_materia_id_carrera_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carrera_materia
    ADD CONSTRAINT carrera_materia_id_carrera_fkey FOREIGN KEY (id_carrera) REFERENCES public.carreras(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: carrera_materia carrera_materia_id_materia_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carrera_materia
    ADD CONSTRAINT carrera_materia_id_materia_fkey FOREIGN KEY (id_materia) REFERENCES public.materias(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: carreras carreras_id_facultad_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carreras
    ADD CONSTRAINT carreras_id_facultad_fkey FOREIGN KEY (id_facultad) REFERENCES public.facultades(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: codigos_qr codigos_qr_estudiante_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.codigos_qr
    ADD CONSTRAINT codigos_qr_estudiante_id_fkey FOREIGN KEY (estudiante_id) REFERENCES public.estudiantes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: codigos_qr codigos_qr_examen_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.codigos_qr
    ADD CONSTRAINT codigos_qr_examen_id_fkey FOREIGN KEY (examen_id) REFERENCES public.examenes(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: docente_colaborador docente_colaborador_aprobado_por_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.docente_colaborador
    ADD CONSTRAINT docente_colaborador_aprobado_por_fkey FOREIGN KEY (aprobado_por) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: docente_colaborador docente_colaborador_id_colaborador_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.docente_colaborador
    ADD CONSTRAINT docente_colaborador_id_colaborador_fkey FOREIGN KEY (id_colaborador) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: docente_colaborador docente_colaborador_id_docente_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.docente_colaborador
    ADD CONSTRAINT docente_colaborador_id_docente_fkey FOREIGN KEY (id_docente) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: estudiantes estudiantes_carga_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.estudiantes
    ADD CONSTRAINT estudiantes_carga_id_fkey FOREIGN KEY (carga_id) REFERENCES public.cargas_estudiantes(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: estudiantes estudiantes_usuario_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.estudiantes
    ADD CONSTRAINT estudiantes_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: examen_carrera_materia examen_carrera_materia_id_carrera_id_materia_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_carrera_materia
    ADD CONSTRAINT examen_carrera_materia_id_carrera_id_materia_fkey FOREIGN KEY (id_carrera, id_materia) REFERENCES public.carrera_materia(id_carrera, id_materia) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: examen_carrera_materia examen_carrera_materia_id_examen_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_carrera_materia
    ADD CONSTRAINT examen_carrera_materia_id_examen_fkey FOREIGN KEY (id_examen) REFERENCES public.examenes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: examen_controlador examen_controlador_asignado_por_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_controlador
    ADD CONSTRAINT examen_controlador_asignado_por_fkey FOREIGN KEY (asignado_por) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: examen_controlador examen_controlador_id_colaborador_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_controlador
    ADD CONSTRAINT examen_controlador_id_colaborador_fkey FOREIGN KEY (id_colaborador) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: examen_controlador examen_controlador_id_examen_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_controlador
    ADD CONSTRAINT examen_controlador_id_examen_fkey FOREIGN KEY (id_examen) REFERENCES public.examenes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: examen_estudiante examen_estudiante_id_estudiante_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_estudiante
    ADD CONSTRAINT examen_estudiante_id_estudiante_fkey FOREIGN KEY (id_estudiante) REFERENCES public.estudiantes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: examen_estudiante examen_estudiante_id_examen_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examen_estudiante
    ADD CONSTRAINT examen_estudiante_id_examen_fkey FOREIGN KEY (id_examen) REFERENCES public.examenes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: examenes examenes_id_reservaAmbiente_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examenes
    ADD CONSTRAINT "examenes_id_reservaAmbiente_fkey" FOREIGN KEY ("id_reservaAmbiente") REFERENCES public.reserva_ambiente(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: examenes examenes_id_usuario_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.examenes
    ADD CONSTRAINT examenes_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: expulsion expulsion_docenteId_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.expulsion
    ADD CONSTRAINT "expulsion_docenteId_fkey" FOREIGN KEY (docente_id) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: expulsion expulsion_estudianteId_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.expulsion
    ADD CONSTRAINT "expulsion_estudianteId_fkey" FOREIGN KEY (estudiante_id) REFERENCES public.estudiantes(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: expulsion expulsion_examenId_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.expulsion
    ADD CONSTRAINT "expulsion_examenId_fkey" FOREIGN KEY (examen_id) REFERENCES public.examenes(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: fotos_estudiante fotos_estudiante_estudiante_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fotos_estudiante
    ADD CONSTRAINT fotos_estudiante_estudiante_id_fkey FOREIGN KEY (estudiante_id) REFERENCES public.estudiantes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: incidencia_ingreso incidencia_ingreso_id_estudiante_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.incidencia_ingreso
    ADD CONSTRAINT incidencia_ingreso_id_estudiante_fkey FOREIGN KEY (id_estudiante) REFERENCES public.estudiantes(id) ON UPDATE CASCADE ON DELETE SET NULL;


--
-- Name: incidencia_ingreso incidencia_ingreso_id_examen_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.incidencia_ingreso
    ADD CONSTRAINT incidencia_ingreso_id_examen_fkey FOREIGN KEY (id_examen) REFERENCES public.examenes(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: incidencia_ingreso incidencia_ingreso_registrado_por_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.incidencia_ingreso
    ADD CONSTRAINT incidencia_ingreso_registrado_por_fkey FOREIGN KEY (registrado_por) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: ingresos ingresos_estudiante_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ingresos
    ADD CONSTRAINT ingresos_estudiante_id_fkey FOREIGN KEY (estudiante_id) REFERENCES public.estudiantes(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: ingresos ingresos_examen_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ingresos
    ADD CONSTRAINT ingresos_examen_id_fkey FOREIGN KEY (examen_id) REFERENCES public.examenes(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: ingresos ingresos_registrado_por_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ingresos
    ADD CONSTRAINT ingresos_registrado_por_fkey FOREIGN KEY (registrado_por) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: permisos permisos_modulo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permisos
    ADD CONSTRAINT permisos_modulo_id_fkey FOREIGN KEY (modulo_id) REFERENCES public.modulos(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: reserva_ambiente reserva_ambiente_ambiente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reserva_ambiente
    ADD CONSTRAINT reserva_ambiente_ambiente_id_fkey FOREIGN KEY (ambiente_id) REFERENCES public.ambientes(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: reserva_ambiente reserva_ambiente_docente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reserva_ambiente
    ADD CONSTRAINT reserva_ambiente_docente_id_fkey FOREIGN KEY (docente_id) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: reserva_ambiente reserva_ambiente_horario_fijo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reserva_ambiente
    ADD CONSTRAINT reserva_ambiente_horario_fijo_id_fkey FOREIGN KEY (horario_fijo_id) REFERENCES public.horario_fijo(id) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: restauraciones_respaldo restauraciones_respaldo_fecha_respaldo_archivo_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.restauraciones_respaldo
    ADD CONSTRAINT restauraciones_respaldo_fecha_respaldo_archivo_fkey FOREIGN KEY (fecha_respaldo, archivo) REFERENCES public.ejecuciones_respaldo(fecha_hora, archivo) ON UPDATE CASCADE ON DELETE RESTRICT;


--
-- Name: rol_modulo rol_modulo_modulo_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rol_modulo
    ADD CONSTRAINT rol_modulo_modulo_id_fkey FOREIGN KEY (modulo_id) REFERENCES public.modulos(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: rol_modulo rol_modulo_rol_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rol_modulo
    ADD CONSTRAINT rol_modulo_rol_id_fkey FOREIGN KEY (rol_id) REFERENCES public.roles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: rol_permiso rol_permiso_permiso_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rol_permiso
    ADD CONSTRAINT rol_permiso_permiso_id_fkey FOREIGN KEY (permiso_id) REFERENCES public.permisos(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: rol_permiso rol_permiso_rol_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rol_permiso
    ADD CONSTRAINT rol_permiso_rol_id_fkey FOREIGN KEY (rol_id) REFERENCES public.roles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: token_recuperacion token_recuperacion_id_usuario_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.token_recuperacion
    ADD CONSTRAINT token_recuperacion_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: usuario_alcance usuario_alcance_id_carrera_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_alcance
    ADD CONSTRAINT usuario_alcance_id_carrera_fkey FOREIGN KEY (id_carrera) REFERENCES public.carreras(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: usuario_alcance usuario_alcance_id_facultad_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_alcance
    ADD CONSTRAINT usuario_alcance_id_facultad_fkey FOREIGN KEY (id_facultad) REFERENCES public.facultades(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: usuario_alcance usuario_alcance_id_materia_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_alcance
    ADD CONSTRAINT usuario_alcance_id_materia_fkey FOREIGN KEY (id_materia) REFERENCES public.materias(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: usuario_alcance usuario_alcance_id_usuario_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_alcance
    ADD CONSTRAINT usuario_alcance_id_usuario_fkey FOREIGN KEY (id_usuario) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: usuario_rol usuario_rol_rol_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_rol
    ADD CONSTRAINT usuario_rol_rol_id_fkey FOREIGN KEY (rol_id) REFERENCES public.roles(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- Name: usuario_rol usuario_rol_usuario_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario_rol
    ADD CONSTRAINT usuario_rol_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES public.usuarios(id) ON UPDATE CASCADE ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--

