# Internal Architecture (`fbmcp-docker`)

This document describes the internal design of `fbmcp-docker` based on its Compose definitions, Dockerfiles, entrypoints, SQL scripts, preflight scripts, Caddy configuration, Keycloak sync scripts, CI workflows, and operational scripts.

## 1. Compose Stack Topology

`fbmcp-docker` splits deployment into two independent Compose projects and one override file:

| File | Default Project | Purpose |
|---|---|---|
| `docker-compose.auth.yml` | `fbmcp-auth` (via `-p fbmcp-auth`) | Standalone identity deployment: `preflight`, `keycloak-postgres`, `keycloak`, `keycloak-sync`, `fbmcp-a`. |
| `docker-compose.yml` | Directory default or per-stack project | Application deployment: `preflight`, `postgres`, 3 DB init jobs (`fbmcpc-db`, `fbmcp-crud-db`, `fbmcp-crud-monitoring-db`), `fbmcp-c`, `daph`, `fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`, `fbmcp-query`, `fbmcp-admin`, `fbmcp-houses-mcp`, `fbmcp-assist`, `fbmcp-ml`, `fbmcp-w`, and optional `proxy` (`--profile proxy`). |
| `docker-compose.headless.yml` | Override layered on `docker-compose.yml` | Enables `Monitoring__Headless=true` on `fbmcp-c`, overrides alert/portal URLs and CORS origin on `fbmcp-c` and `fbmcp-crud-monitoring`, and moves `daph` to `profiles: ["headed"]`. |

Every third-party base image in both Compose files and all Dockerfiles is pinned by SHA-256 digest (`postgres:17`, `quay.io/keycloak/keycloak:26.4`, `caddy:2.10`, `node:22-slim`, `nginxinc/nginx-unprivileged:1.27-alpine`, `mcr.microsoft.com/dotnet/sdk:10.0-noble`, `mcr.microsoft.com/dotnet/aspnet:10.0-noble`, `mcr.microsoft.com/dotnet/runtime-deps:10.0-noble`).

## 2. Container Hardening and Resource Budgets

### Hardening Anchors

Both Compose files define shared YAML anchors:

- `x-hardened`: `cap_drop: [ALL]` and `security_opt: ["no-new-privileges:true"]`. Applied to every container.
- `x-postgres-caps`: `cap_drop: [ALL]`, `cap_add: [CHOWN, DAC_OVERRIDE, FOWNER, SETGID, SETUID]`, `security_opt: ["no-new-privileges:true"]`. Applied only to `postgres` and `keycloak-postgres` so the PostgreSQL entrypoint can adjust ownership and drop to the `postgres` user.
- `proxy` adds `cap_add: [NET_BIND_SERVICE]` on top of `x-hardened` to bind ports 80 and 443.

### Read-Only Root Filesystems and `tmpfs`

All application containers, one-shot preflight/DB init jobs, `fbmcp-a`, and `proxy` run with `read_only: true`. Writable runtime paths are mounted explicitly via `tmpfs` or named volumes:

- `fbmcp-c`: `tmpfs: ["/tmp:size=1g"]`, volume `alerts_keys:/keys`.
- `fbmcp-w`: `tmpfs: ["/tmp:size=1g"]`, volume `agent_data:/data`.
- `daph`: `tmpfs: ["/tmp:size=16m"]` (holds generated `/tmp/daph-config.json` and `/tmp/daph-security-headers.conf`).
- `fbmcp-crud-real-estate`, `fbmcp-query`, `fbmcp-admin`, `fbmcp-houses-mcp`, `fbmcp-assist`, `fbmcp-a`: `tmpfs: ["/tmp:size=64m"]`.
- `fbmcp-crud-monitoring`: `tmpfs: ["/tmp:size=64m"]`, volume `incidents_keys:/keys`.
- `fbmcp-ml`: `tmpfs: ["/tmp:size=128m"]`, volume `ml_data:/app/data`.
- `reviews-sort`, `reviews-reply`: `tmpfs: ["/tmp:size=64m"]`, user `65534`, no volumes.
- `fbmcp-assist`: also mounts `assist_data:/app/data`.
- `proxy`: mounts `caddy_data:/data` and `caddy_config:/config`.
- Non-root runtime users: `.NET` services run as `USER app` (uid 1654); `daph` runs as unprivileged nginx (uid 101).

### Default Memory and CPU Budgets

| Service | Default `mem_limit` | Default `cpus` | Override Variables |
|---|---|---|---|
| `preflight` (app & auth) | `64m` | — | — |
| `postgres` | `4g` | `1.0` | `POSTGRES_MEMORY`, `POSTGRES_CPUS` |
| `fbmcpc-db`, `fbmcp-crud-db`, `fbmcp-crud-monitoring-db` | `128m` | — | — |
| `fbmcp-c` | `2g` | `1.0` | `FBMCPC_MEMORY`, `FBMCPC_CPUS` |
| `daph` | `128m` | — | — |
| `fbmcp-crud-real-estate` | `512m` | `0.5` | `FBMCP_CRUD_MEMORY`, `FBMCP_CRUD_CPUS` |
| `fbmcp-crud-monitoring` | `512m` | `0.5` | `FBMCP_CRUD_MEMORY`, `FBMCP_CRUD_CPUS` |
| `fbmcp-query` | `512m` | `0.5` | `FBMCP_QUERY_MEMORY`, `FBMCP_QUERY_CPUS` |
| `fbmcp-admin` | `256m` | `0.25` | `FBMCP_ADMIN_MEMORY`, `FBMCP_ADMIN_CPUS` |
| `fbmcp-houses-mcp` | `256m` | `0.25` | `FBMCP_HOUSES_MEMORY`, `FBMCP_HOUSES_CPUS` |
| `fbmcp-assist` | `512m` | `0.5` | `FBMCP_ASSIST_MEMORY`, `FBMCP_ASSIST_CPUS` |
| `fbmcp-ml` | `1g` | `1.0` | `FBMCP_ML_MEMORY`, `FBMCP_ML_CPUS` |
| `reviews-sort` (`--profile reviews`) | `5g` | `4` | `REVIEW_SORT_MEMORY`, `REVIEW_MODEL_CPUS` |
| `reviews-reply` (`--profile reviews`) | `8g` | `4` | `REVIEW_REPLY_MEMORY`, `REVIEW_MODEL_CPUS` |
| `fbmcp-w` | `8g` | `5.5` | `FBMCP_MEMORY`, `FBMCP_CPUS` (also passed as `FBMCP_CPU_CORES`) |
| `proxy` | `256m` | — | — |
| `keycloak-postgres` | `512m` | — | `KEYCLOAK_POSTGRES_MEMORY` |
| `keycloak` | `1536m` | — | `KEYCLOAK_MEMORY` |
| `keycloak-sync` | `512m` | — | — |
| `fbmcp-a` | `256m` | `0.25` | `FBMCP_AUTH_MEMORY`, `FBMCP_AUTH_CPUS` |

## 3. Networks and Volumes

### Networks

- **Application stack (`docker-compose.yml`)**:
  - `edge`: Fixed IPAM subnet `${EDGE_SUBNET:-172.30.80.0/24}`. `proxy` gets a fixed IPv4 address `${PROXY_ADDRESS:-172.30.80.10}`, which `fbmcp-c` trusts via `ForwardedHeaders__KnownProxies__0`. Connected: `proxy`, `daph`, `fbmcp-c`, `fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`, `fbmcp-query`, `fbmcp-admin`, `fbmcp-houses-mcp`, `fbmcp-assist`.
  - `app`: Internal service-to-service bridge. Connected: `fbmcp-c`, `fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`, `fbmcp-query`, `fbmcp-admin`, `fbmcp-houses-mcp`, `fbmcp-assist`, `fbmcp-ml`. `fbmcp-ml` is attached only to `app` and publishes no host ports.
  - `data` (`internal: true`): No external routing. Connected: `postgres`, `fbmcpc-db`, `fbmcp-crud-db`, `fbmcp-crud-monitoring-db`, `fbmcp-c`, `fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`.
  - `models` (`internal: true`): No external routing. Connected: `reviews-sort`, `reviews-reply`, `fbmcp-crud-real-estate`.
  - `fbmcp-w` uses `network_mode: "service:fbmcp-c"` so it posts to `http://127.0.0.1:5080` over loopback.
  - `preflight` runs with `network_mode: none`.
- **Auth stack (`docker-compose.auth.yml`)**:
  - `kcdata` (`internal: true`): `keycloak-postgres` and `keycloak`.
  - `auth`: `keycloak`, `keycloak-sync`, and `fbmcp-a`.
  - `preflight` runs with `network_mode: none`.

### Named Volumes

- App stack: `pgdata` (PostgreSQL data), `agent_data` (`fbmcp-w` `/data`), `assist_data` (`fbmcp-assist` `/app/data`), `ml_data` (`fbmcp-ml` `/app/data`), `alerts_keys` (`fbmcp-c` `/keys`), `incidents_keys` (`fbmcp-crud-monitoring` `/keys`), `caddy_data` (`/data`), `caddy_config` (`/config`). The `fbmcp-c` and `fbmcp-crud` images contain an empty `/keys` folder owned by `app` (uid 1654), so a new key volume belongs to the user the service runs as.
- Auth stack: `kcdata` (`keycloak-postgres` `/var/lib/postgresql/data`).

## 4. Build Contexts, Secrets, and Release Manifest

- `components.json` records the release version (`4.1.0`), registry (`ghcr.io/fbmcp`), and pinned release tags for 14 component repositories (`fbme`, `fbmp`, `fbma`, `fbmq`, `fbmdr`, `fbmcp-plugs`, `fbmcp-w`, `fbmcp-c`, `daph`, `fbmcp-ai`, `fbmcp-l`, `fbmcp-a`, `fbmcp-crud`, `fbmcp-ml`).
- Multi-repo builds use BuildKit `additional_contexts`:
  - `fbmcp-w` pulls `fbme`, `fbmp`, `fbma`, `fbmq`, `fbmdr`, `plugs`, and `docker_cfg` (`./fbmcp-w`).
  - `fbmcp-c` pulls `fbmcp_w: service:fbmcp-w` (to embed `/app/fbmcp-w/fbmcp` and its native runtimes for the workflow sandbox) and `fbmcp_a: ../fbmcp-a`.
  - `daph` pulls `docker_cfg: ./daph` and mounts BuildKit secrets `integrity_signing_key` (`INTEGRITY_SIGNING_KEY`, required) and `integrity_key_id` (`INTEGRITY_KEY_ID`).
  - `fbmcp-crud-real-estate` and `fbmcp-crud-monitoring` share `fbmcp-crud/Dockerfile` parameterized by `VERTICAL` and `PROJECT` build args plus `fbmcp_a: ../fbmcp-a`.
  - `fbmcp-query`, `fbmcp-admin`, `fbmcp-houses-mcp` pull `fbmcp_ai_shared: ../fbmcp-ai/shared` and `fbmcp_a: ../fbmcp-a`.
  - `fbmcp-assist` pulls `fbmcp_ai_shared`, `fbmcp_a`, and `fbmcp_ai_domains: ../fbmcp-ai/domains`.
  - `fbmcp-ml` builds from `../fbmcp-ml/Dockerfile`.
  - `fbmcp-a` builds from `../fbmcp-a` using `fbmcp-a/Dockerfile`.

## 5. Startup Gates, Provisioning, Proxy, and Scripts

- **Preflight (`preflight/check.sh`, `preflight/auth-check.sh`)**: Run as one-shot containers with `network_mode: none` before PostgreSQL starts. Reject default or short secrets, non-`https://` public URLs, and (for auth) any `KEYCLOAK_PROXY_HEADERS` value other than `xforwarded`.
- **PostgreSQL provisioning (`postgres/app-role.sql`, `postgres/create-db.sql`)**: Three idempotent `psql` one-shot services create or update non-superuser `LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION` roles (`fbmcpc_app` and `fbmcp_crud_app`), transfer ownership of `public` schema objects, enable `pg_stat_statements`, and grant `pg_read_all_stats`.
- **Keycloak theme & sync (`keycloak/entrypoint.sh`, `keycloak/sync-realm.sh`)**: `entrypoint.sh` copies `keycloak/theme/daph` and `./brand` into `/opt/keycloak/themes/daph`, generates `css/brand.css`, `js/brand.js`, and `messages_en.properties`, unsets empty `KC_PROXY_HEADERS`, and executes `kc.sh`. After Keycloak becomes healthy, `keycloak-sync` applies realm security policies, TOTP default action, portal redirect URIs/origins (`DAPH_URL` + `PORTAL_URLS`), `fbmcp-crud`, `fbmcp-a` secret/token-exchange/roles/migration, optional `fbmcp-admin` scope, optional `fbmcp-headless` service-account client, and master realm `frontendUrl`.
- **Reverse proxy (`proxy/Caddyfile`)**: Routes 10 `{$*_URL}` sites with HSTS, `nosniff`, `Referrer-Policy`, `-Server`, per-site request body limits (1 MB default, 4 MB for `fbmcp-admin`, 33 MB for `fbmcp-c`), `frame-ancestors 'none'` on API sites, and 404 blocks on Keycloak `/admin*` + `/realms/master*` and `fbmcp-assist` `/internal*`.
- **Operational scripts (`scripts/`)**: `_common.sh` defines the 5 local stack directories (`monitoring`, `hotels`, `school`, `financial`, `real-estate`), module-to-service mappings, license sync from `fbmcp-l`, readiness/health waits, agent network reattachment (`fix_agent_network`), and smoke checks through Caddy.
