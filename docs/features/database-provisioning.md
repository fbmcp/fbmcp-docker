# Database Provisioning (`postgres/`)

Application services do not connect to PostgreSQL as the superuser (`POSTGRES_USER`). Before each API starts, a one-shot `psql` container connects to `postgres` on the internal `data` network as the superuser, provisions the service's database and dedicated non-superuser role, and exits.

## Provisioning Jobs in `docker-compose.yml`

| Init Service | Script | Target Database | Role Variable (Default) | Password Variable | Dependent API |
|---|---|---|---|---|---|
| `fbmcpc-db` | `postgres/app-role.sql` | `${POSTGRES_DB:-fbmcpc}` | `FBMCPC_DB_USER` (`fbmcpc_app`) | `FBMCPC_DB_PASSWORD` | `fbmcp-c` |
| `fbmcp-crud-db` | `postgres/create-db.sql` | `fbmcp_crud_real_estate` | `FBMCP_CRUD_DB_USER` (`fbmcp_crud_app`) | `FBMCP_CRUD_DB_PASSWORD` | `fbmcp-crud-real-estate` |
| `fbmcp-crud-monitoring-db` | `postgres/create-db.sql` | `fbmcp_crud_monitoring` | `FBMCP_CRUD_DB_USER` (`fbmcp_crud_app`) | `FBMCP_CRUD_DB_PASSWORD` | `fbmcp-crud-monitoring` |

All three jobs use the pinned `postgres:17` image with `x-hardened`, `read_only: true`, `mem_limit: 128m`, `--set=ON_ERROR_STOP=1`, and wait for `postgres` `service_healthy`.

## `postgres/app-role.sql`

Takes `psql` variables `app_user`, `app_password`, and `db`. Safe to run on every startup:

1. Creates `app_user` with `LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION` if it does not exist.
2. Runs `ALTER ROLE` to enforce those attributes and synchronize the password from `app_password`.
3. Sets `app_user` as the owner of database `db` and schema `public`.
4. Transfers ownership of any existing tables (`r`), partitioned tables (`p`), standalone sequences (`S` not auto/internal dependencies), views (`v`), and materialized views (`m`) in schema `public` that are not already owned by `app_user`.
5. Executes `CREATE EXTENSION IF NOT EXISTS pg_stat_statements` (requiring superuser privileges) and grants `pg_read_all_stats` to `app_user`.

## `postgres/create-db.sql`

Takes `psql` variables `app_user`, `app_password`, and `db`:

1. Creates database `db` if it does not exist in `pg_database`.
2. Connects to `db` (`\connect :"db"`) and includes `app-role.sql` (`\ir app-role.sql`) to provision the role, ownership, and `pg_stat_statements` inside the new database.
