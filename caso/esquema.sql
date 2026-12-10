\set ON_ERROR_STOP on
CREATE ROLE recepcion13 LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT;
CREATE DATABASE ti3062_13;
REVOKE CONNECT, TEMPORARY ON DATABASE ti3062_13 FROM PUBLIC;
GRANT CONNECT ON DATABASE ti3062_13 TO recepcion13;
\connect ti3062_13
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
CREATE TABLE productos (id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY, nombre text NOT NULL UNIQUE);
CREATE TABLE recepciones (id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, producto_id integer NOT NULL REFERENCES productos(id), cantidad integer NOT NULL CHECK (cantidad BETWEEN 1 AND 9999), fecha timestamptz NOT NULL DEFAULT now());
INSERT INTO productos(nombre) VALUES ('Arroz de muestra 1 kg'),('Agua de muestra 1,5 L'),('Galletas de muestra 120 g');
GRANT USAGE ON SCHEMA public TO recepcion13;
GRANT SELECT ON productos, recepciones TO recepcion13;
GRANT INSERT (producto_id, cantidad) ON recepciones TO recepcion13;
GRANT USAGE ON SEQUENCE recepciones_id_seq TO recepcion13;

