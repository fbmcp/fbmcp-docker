-- Copyright (c) 2026 Ioannis Brant-Ioannidis
-- SPDX-License-Identifier: MIT
--
-- fbmcp-c's own database role: it owns the database fbmcpc and its tables, but is not a superuser and cannot create
-- roles or databases. Run by the fbmcpc-db service before every fbmcp-c start, as the PostgreSQL superuser. Safe to
-- run again: it creates what is missing, sets the password from .env (FBMCPC_DB_PASSWORD) and hands any table the
-- superuser still owns to the app role.
-- Variables (psql -v): app_user, app_password, db.

SELECT format('CREATE ROLE %I LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION', :'app_user')
WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = :'app_user') \gexec

ALTER ROLE :"app_user" WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION PASSWORD :'app_password';

ALTER DATABASE :"db" OWNER TO :"app_user";
ALTER SCHEMA public OWNER TO :"app_user";

-- Tables, sequences and views created before, by the superuser.
SELECT format('ALTER %s %I.%I OWNER TO %I',
              CASE c.relkind WHEN 'S' THEN 'SEQUENCE' WHEN 'v' THEN 'VIEW' WHEN 'm' THEN 'MATERIALIZED VIEW' ELSE 'TABLE' END,
              n.nspname, c.relname, :'app_user')
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'p', 'S', 'v', 'm')
  AND pg_get_userbyid(c.relowner) <> :'app_user'
  AND NOT (c.relkind = 'S' AND EXISTS (SELECT FROM pg_depend d WHERE d.objid = c.oid AND d.deptype IN ('a', 'i'))) \gexec

-- pg_stat_statements (shared_preload_libraries) needs a superuser to create; fbmcp-c only reads it.
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
GRANT pg_read_all_stats TO :"app_user";
