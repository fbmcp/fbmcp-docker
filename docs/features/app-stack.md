# Application Stack (`docker-compose.yml`)

`docker-compose.yml` defines the application deployment: PostgreSQL, database provisioning jobs, `fbmcp-c`, `daph`, domain CRUD APIs, MCP servers, `fbmcp-assist`, `fbmcp-ml`, the bundled `fbmcp-w` agent, startup preflight validation, and the optional Caddy reverse proxy.

## Services and Startup Order

1. **`preflight`**: Runs `preflight/check.sh` with `network_mode: none` and `read_only: true`. Must complete with exit code 0 before `postgres` starts.
2. **`postgres`**: PostgreSQL 17 on the internal `data` network (`pgdata` volume). Tuned via CLI flags:
   - `shared_buffers=${POSTGRES_SHARED_BUFFERS:-2GB}`
   - `max_wal_size=${POSTGRES_MAX_WAL_SIZE:-48GB}`
   - `max_locks_per_transaction=${POSTGRES_MAX_LOCKS:-512}`
   - `checkpoint_completion_target=0.9`
   - `checkpoint_timeout=${POSTGRES_CHECKPOINT_TIMEOUT:-30min}`
   - `wal_compression=${POSTGRES_WAL_COMPRESSION:-lz4}`
   - `synchronous_commit=${POSTGRES_SYNCHRONOUS_COMMIT:-off}`
   - `wal_buffers=${POSTGRES_WAL_BUFFERS:-128MB}`
   - `track_io_timing=on`, `track_wal_io_timing=on`, `shared_preload_libraries=pg_stat_statements`
   - `POSTGRES_INITDB_ARGS="--locale-provider=builtin --builtin-locale=C.UTF-8"`
   - Healthcheck: `pg_isready -U ${POSTGRES_USER:-fbmcpc} -d ${POSTGRES_DB:-fbmcpc}` (5s interval, 20 retries).
3. **Database provisioning jobs** (run after `postgres` is healthy):
   - `fbmcpc-db`: Runs `postgres/app-role.sql` to create/update `FBMCPC_DB_USER` (`fbmcpc_app`) on `POSTGRES_DB` (`fbmcpc`).
   - `fbmcp-crud-db`: Runs `postgres/create-db.sql` to create/update `fbmcp_crud_real_estate` owned by `FBMCP_CRUD_DB_USER` (`fbmcp_crud_app`).
   - `fbmcp-crud-monitoring-db`: Runs `postgres/create-db.sql` to create/update `fbmcp_crud_monitoring` owned by `FBMCP_CRUD_DB_USER` (`fbmcp_crud_app`).
4. **Core APIs and ML**:
   - **`fbmcp-c`** (`:5080`, host `${BIND_ADDRESS:-127.0.0.1}:${FBMCPC_PORT:-5080}`): Waits for `fbmcpc-db`. Connects to `postgres`, `fbmcp-a` (`Auth__Audience=fbmcp-c`), `fbmcp-ml` (`http://fbmcp-ml:5250`), `fbmcp-assist` (`http://fbmcp-assist:5100`), and conditionally `fbmcp-crud-monitoring` (`http://fbmcp-crud-monitoring:5130` when `FBMCP_INCIDENTS_URL` is set). Mounts `./licenses:/licenses:ro` and `alerts_keys:/keys`. Healthcheck: `curl -fsS http://127.0.0.1:5080/health/ready`. `SEPARATE_USERS` and `FBMCPC_MONITORING` set `Access__SeparateUsers` and `Monitoring__Enabled` ([separate-users.md](./separate-users.md)).
   - **`fbmcp-crud-real-estate`** (`:5130`, host `${FBMCP_CRUD_PORT:-5130}`): Waits for `fbmcp-crud-db`. Audience `fbmcp-crud`. Passes optional `Channex__*` and `ReviewAi__*` settings. Healthcheck: `curl -fsS http://127.0.0.1:5130/health/ready`.
   - **`fbmcp-crud-monitoring`** (`:5130`, host `${FBMCP_INCIDENTS_PORT:-5131}`): Waits for `fbmcp-crud-monitoring-db`. Audience `fbmcp-crud`. Mounts `incidents_keys:/keys`. Healthcheck: `curl -fsS http://127.0.0.1:5130/health/ready`.
   - **`fbmcp-ml`** (`:5250`, no host port): Attached only to `app` network. Mounts `ml_data:/app/data` (`FBMCP_ML_MODELS_DIR=/app/data/models`). Authenticated with `FBMCP_ML_API_TOKEN=${FBMCP_ML_SECRET}`. Healthcheck: Python `urllib.request.urlopen('http://127.0.0.1:5250/healthz')`.
   - **`reviews-sort`**, **`reviews-reply`** (`:8080`, no host port, only with `--profile reviews`): The models that read guests' reviews ([review-models.md](./review-models.md)).
5. **Portal, MCP servers, AI assistant, and agent**:
   - **`daph`** (`:8080`, host `${DAPH_PORT:-4200}`): Waits for `fbmcp-c`. Mounts `./licenses:/licenses:ro` and `./brand:/usr/share/nginx/html/brand:ro`. Healthcheck: `wget -qO- http://127.0.0.1:8080/config.json`.
   - **`fbmcp-query`** (`:5090`, host `${FBMCP_QUERY_PORT:-5090}`): Waits for `fbmcp-c`. Audience `fbmcp-mcp`. Healthcheck: `curl -fsS http://127.0.0.1:5090/health`.
   - **`fbmcp-admin`** (`:5110`, host `${FBMCP_ADMIN_PORT:-5110}`): Waits for `fbmcp-c`. Audience `fbmcp-admin`. Calls `fbmcp-c` and `fbmcp-assist`. Healthcheck: `curl -fsS http://127.0.0.1:5110/health`.
   - **`fbmcp-houses-mcp`** (`:5140`, host `${FBMCP_HOUSES_PORT:-5140}`): Waits for `fbmcp-crud-real-estate`. Audience `fbmcp-mcp`, exchanges for `fbmcp-crud`. Healthcheck: `curl -fsS http://127.0.0.1:5140/health`.
   - **`fbmcp-assist`** (`:5100`, host `${FBMCP_ASSIST_PORT:-5100}`): Waits for `fbmcp-query`. Audience `fbmcp-assist`. Calls `fbmcp-c`, `fbmcp-query`, and conditionally `fbmcp-houses-mcp` (when `FBMCP_CRUD_URL` is set). Maps `host.docker.internal:host-gateway` via `extra_hosts` and mounts `assist_data:/app/data`. Healthcheck: `curl -fsS http://127.0.0.1:5100/health`.
   - **`fbmcp-w`**: Waits for `fbmcp-c` and uses `network_mode: "service:fbmcp-c"` (`FBMCP_API_URL=http://127.0.0.1:5080`). Mounts `agent_data:/data`, `./input:/data/input`, `./licenses:/licenses:ro`, and optional `env_file: ./sources.env`. Exits 0 immediately if `FBMCP_API_TOKEN` is empty. `stop_grace_period: 60s`.
   - **`proxy`** (`profiles: ["proxy"]`): Caddy 2.10 on `edge` at `${PROXY_ADDRESS:-172.30.80.10}`, publishing `80`, `443/tcp`, and `443/udp`. Mounts `./proxy/Caddyfile` and `./proxy/sites` read-only.

## Bundled Agent Entrypoint (`fbmcp-w/entrypoint.sh`)

On startup, `fbmcp-w/entrypoint.sh`:
1. Creates `/data/work`, `/data/workflows`, `/data/audit`, `/data/backup`, and `/data/input`.
2. Polls `${API_URL}/health/ready` up to 60 times (2s interval).
3. Exits 0 if `FBMCP_API_TOKEN` is empty.
4. Renders `/data/fbmcp.json` from `/opt/fbmcp/fbmcp.template.json` using `jq`, injecting:
   - `instanceId`, `remote.baseUrl`, `license.dir="/licenses"`, `remote.workflows` (from `FBMCP_WORKFLOWS`)
   - `runtime.allowedApiHosts` (union of `FBMCP_API_HOSTS` and `FBMCP_HTTP_API_HOSTS`)
   - `runtime.allowedHttpApiHosts` (`FBMCP_HTTP_API_HOSTS`)
   - `runtime.allowedConnections` (`FBMCP_DB_HOSTS`)
   - `runtime.allowedEnv` (`FBMCP_ALLOWED_ENV`)
   - `runtime.plugs` resolved by name from `/opt/fbmcp/plugs.json` (`dubai-dld`, `abudhabi-adrec`, `agency-listings`); fails if an unknown plug name is given.
5. Runs `/opt/fbmcp/fbmcp version`, `/opt/fbmcp/fbmcp validate --config /data/fbmcp.json`, and `exec /opt/fbmcp/fbmcp serve --config /data/fbmcp.json`.

## Usage

```bash
# Build and start application services (loopback ports only)
docker compose up -d --build

# Start with Caddy reverse proxy on ports 80 and 443
docker compose --profile proxy up -d
```
