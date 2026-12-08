-- Copyright (c) 2026 Ioannis Brant-Ioannidis
-- SPDX-License-Identifier: MIT
--
-- Keycloak's database and user on the stack's PostgreSQL. Run by the keycloak-db service before every Keycloak start,
-- so it also works on a pgdata volume created before Keycloak used PostgreSQL. Safe to run again: it creates what is
-- missing and sets the password from .env (KEYCLOAK_DB_PASSWORD) each time.
-- Variables (psql -v): kc_user, kc_password.

SELECT format('CREATE ROLE %I LOGIN', :'kc_user')
WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = :'kc_user') \gexec

ALTER ROLE :"kc_user" WITH LOGIN PASSWORD :'kc_password';

-- The owner, so Keycloak can create its tables in the public schema (PostgreSQL 15 and newer).
SELECT format('CREATE DATABASE keycloak OWNER %I', :'kc_user')
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'keycloak') \gexec

-- The server runs with synchronous_commit=off for bulk ingest. Users and sessions must survive a crash.
ALTER DATABASE keycloak SET synchronous_commit = on;
