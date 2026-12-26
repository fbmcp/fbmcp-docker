-- Copyright (c) 2026 Ioannis Brant-Ioannidis
-- SPDX-License-Identifier: MIT
--
-- A database of its own for a service that shares the PostgreSQL server (the fbmcp-crud APIs), owned by the
-- service's own role. Run as the superuser, connected to any database. Safe to run again: it creates the database
-- when it is missing, then does what app-role.sql does in it.
-- Variables (psql -v): app_user, app_password, db.

SELECT format('CREATE DATABASE %I', :'db')
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = :'db') \gexec

\connect :"db"
\ir app-role.sql
