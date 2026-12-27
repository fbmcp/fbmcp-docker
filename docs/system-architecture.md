# System Architecture (`fbmcp-suite` Orchestration)

`fbmcp-docker` is the deployment layer that wires the `fbmcp-suite` repositories into two collaborating Docker Compose stacks: an **auth deployment** (`docker-compose.auth.yml`) and one or more **application deployments** (`docker-compose.yml`, optionally combined with `docker-compose.headless.yml` and `--profile proxy`).

## 1. Service and Port Map

### Auth Deployment (`docker-compose.auth.yml`)

| Service | Source Repo | Container Port | Host Port (Default) | Bind Address | Networks |
|---|---|---|---|---|---|
| `keycloak-postgres` | `postgres:17` | 5432 | — | — | `kcdata` (internal) |
| `keycloak` | `quay.io/keycloak/keycloak:26.4` | 8080 (HTTP), 9000 (health) | `8080` (`KEYCLOAK_PORT`) | `0.0.0.0` (`AUTH_BIND_ADDRESS`) | `kcdata`, `auth` |
| `keycloak-sync` | `quay.io/keycloak/keycloak:26.4` | — (one-shot) | — | — | `auth` |
| `fbmcp-a` | `../fbmcp-a` | 5120 | `5120` (`FBMCP_AUTH_PORT`) | `0.0.0.0` (`AUTH_BIND_ADDRESS`) | `auth` |

### Application Deployment (`docker-compose.yml`)

| Service | Source Repo | Container Port | Host Port (Default) | Bind Address | Networks |
|---|---|---|---|---|---|
| `postgres` | `postgres:17` | 5432 | — | — | `data` (internal) |
| `fbmcp-c` | `../fbmcp-c` (+ embedded `fbmcp-w`) | 5080 | `5080` (`FBMCPC_PORT`) | `127.0.0.1` (`BIND_ADDRESS`) | `data`, `app`, `edge` |
| `daph` | `../daph` | 8080 | `4200` (`DAPH_PORT`) | `127.0.0.1` (`BIND_ADDRESS`) | `edge` |
| `fbmcp-crud-real-estate` | `../fbmcp-crud` (`real-estate`) | 5130 | `5130` (`FBMCP_CRUD_PORT`) | `127.0.0.1` (`BIND_ADDRESS`) | `data`, `app`, `edge`, `models` |
| `fbmcp-crud-monitoring` | `../fbmcp-crud` (`monitoring`) | 5130 | `5131` (`FBMCP_INCIDENTS_PORT`) | `127.0.0.1` (`BIND_ADDRESS`) | `data`, `app`, `edge` |
| `fbmcp-query` | `../fbmcp-ai/mcp/fbmcp-query` | 5090 | `5090` (`FBMCP_QUERY_PORT`) | `127.0.0.1` (`BIND_ADDRESS`) | `app`, `edge` |
| `fbmcp-admin` | `../fbmcp-ai/mcp/fbmcp-admin` | 5110 | `5110` (`FBMCP_ADMIN_PORT`) | `127.0.0.1` (`BIND_ADDRESS`) | `app`, `edge` |
| `fbmcp-houses-mcp` | `../fbmcp-ai/domains/real-estate/mcp/fbmcp-houses-mcp` | 5140 | `5140` (`FBMCP_HOUSES_PORT`) | `127.0.0.1` (`BIND_ADDRESS`) | `app`, `edge` |
| `fbmcp-assist` | `../fbmcp-ai/assist/fbmcp-assist` | 5100 | `5100` (`FBMCP_ASSIST_PORT`) | `127.0.0.1` (`BIND_ADDRESS`) | `app`, `edge` |
| `fbmcp-ml` | `../fbmcp-ml` | 5250 | — (internal only) | — | `app` |
| `reviews-sort`, `reviews-reply` (`--profile reviews`) | `fbmcp-reviews` | 8080 | — (internal only) | — | `models` (internal) |
| `fbmcp-w` | `../fbmcp-w` (+ native engines & plugs) | — | — | — | `service:fbmcp-c` |
| `proxy` (`--profile proxy`) | `caddy:2.10` | 80, 443 | `80`, `443` (TCP + UDP) | `0.0.0.0` | `edge` (`172.30.80.10`) |

## 2. Network Boundaries and Traffic Flows

```mermaid
flowchart LR
  Browser["Browser / MCP Client / Remote Agent"] -->|HTTPS 443| Proxy["Caddy proxy (edge: 172.30.80.10)"]

  subgraph AuthStack["Auth Stack (docker-compose.auth.yml)"]
    KC["keycloak :8080"] --- KCPG["keycloak-postgres :5432 (kcdata)"]
    FBMCPA["fbmcp-a :5120"] -->|OIDC/Token/Admin API| KC
  end

  subgraph AppStack["Application Stack (docker-compose.yml)"]
    DAPH["daph :8080 (edge)"]
    FBMCPC["fbmcp-c :5080 (edge, app, data)"]
    FBMCPW["fbmcp-w (service:fbmcp-c)"] -->|http://127.0.0.1:5080| FBMCPC
    PG["postgres :5432 (data)"]
    ML["fbmcp-ml :5250 (app)"]
    ASSIST["fbmcp-assist :5100 (edge, app)"]
    QUERY["fbmcp-query :5090 (edge, app)"]
    ADMIN["fbmcp-admin :5110 (edge, app)"]
    HOUSES["fbmcp-houses-mcp :5140 (edge, app)"]
    CRUD_RE["fbmcp-crud-real-estate :5130 (edge, app, data, models)"]
    REVIEWS["reviews-sort, reviews-reply :8080 (models)"]
    CRUD_MON["fbmcp-crud-monitoring :5130 (edge, app, data)"]

    FBMCPC --> PG
    CRUD_RE --> PG
    CRUD_RE -->|reviews| REVIEWS
    CRUD_MON --> PG
    FBMCPC -->|Ml__Secret| ML
    FBMCPC -->|FBMCP_REPORT_SECRET| ASSIST
    FBMCPC -.->|when FBMCP_INCIDENTS_URL set| CRUD_MON
    ASSIST --> QUERY
    ASSIST -.->|when FBMCP_CRUD_URL set| HOUSES
    ASSIST --> FBMCPC
    QUERY --> FBMCPC
    ADMIN --> FBMCPC
    ADMIN --> ASSIST
    HOUSES --> CRUD_RE
  end

  Proxy --> DAPH
  Proxy --> FBMCPC
  Proxy --> ASSIST
  Proxy --> QUERY
  Proxy --> ADMIN
  Proxy --> HOUSES
  Proxy --> CRUD_RE
  Proxy --> CRUD_MON
  Proxy -->|KEYCLOAK_UPSTREAM| KC
  Proxy -->|FBMCP_AUTH_UPSTREAM| FBMCPA
  AppStack -->|Auth__ServiceUrl + Auth__ServiceSecret| FBMCPA
```

### Upstream and Downstream Service Dependencies

- **Ingestion (`fbmcp-w` -> `fbmcp-c` -> `postgres`)**: `fbmcp-w` compiles and bundles the C++ engines (`fbme`, `fbmp`, `fbma`, `fbmq`, `fbmdr`) and `fbmcp-plugs` (`dubai-dld`, `abudhabi-adrec`, `agency-listings`). It shares `fbmcp-c`'s network namespace to post ingest segments to `http://127.0.0.1:5080` with `FBMCP_API_TOKEN`. External agents post through Caddy (`{$FBMCPC_URL}`, max body `33MB`).
- **Control Plane (`fbmcp-c`)**:
  - Connects to `postgres:5432` database `fbmcpc` as non-superuser `fbmcpc_app` (`Database__MigrateOnStartup=true`).
  - Runs an embedded `fbmcp-w` binary at `/app/fbmcp-w/fbmcp` for the workflow sandbox (`Sandbox__Enabled=true`).
  - Calls `fbmcp-ml` at `http://fbmcp-ml:5250` using `Ml__Secret` (`FBMCP_ML_SECRET`).
  - Calls `fbmcp-assist` at `http://fbmcp-assist:5100` using `Assist__Secret` (`FBMCP_REPORT_SECRET`) for automatic report AI summaries (`/internal/v1/report-summary`, blocked from external access by Caddy).
  - Calls `fbmcp-crud-monitoring` at `http://fbmcp-crud-monitoring:5130` for auto-incidents when `FBMCP_INCIDENTS_URL` is non-empty.
- **Domain CRUD APIs (`fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`)**:
  - Share the PostgreSQL server on the `data` network using dedicated databases (`fbmcp_crud_real_estate`, `fbmcp_crud_monitoring`) owned by `fbmcp_crud_app`.
  - `fbmcp-crud-real-estate` optionally integrates with Channex (`CHANNEX_BASE_URL`, `CHANNEX_API_KEY`, `CHANNEX_WEBHOOK_SECRET`), and with one or two OpenAI-compatible model servers for guests' reviews (`REVIEW_SORT_URL`, `REVIEW_REPLY_URL`).
  - `fbmcp-crud-monitoring` stores encrypted bridge keys in the `incidents_keys` volume (`/keys`).
- **AI Assistant (`fbmcp-assist`)**:
  - Calls `fbmcp-query` (`http://fbmcp-query:5090/mcp`), `fbmcp-c` (`http://fbmcp-c:5080`), and conditionally `fbmcp-houses-mcp` (`http://fbmcp-houses-mcp:5140/mcp` when `FBMCP_CRUD_URL` is set).
  - Connects to an OpenAI-compatible LLM (`LLM_BASE_URL`, `LLM_MODEL`, `LLM_API_KEY`, `host.docker.internal:host-gateway`) or Anthropic (`LLM_PROVIDER=anthropic`, `ANTHROPIC_API_KEY`), restricted by `LLM_ALLOWED_HOSTS`.
  - Persists admin-configured AI settings in `assist_data` (`/app/data`), which override environment defaults.
- **MCP Servers**:
  - `fbmcp-query` (`:5090`): Read-only MCP over `fbmcp-c`.
  - `fbmcp-admin` (`:5110`): Admin MCP over `fbmcp-c` and `fbmcp-assist`.
  - `fbmcp-houses-mcp` (`:5140`): Read-only MCP over `fbmcp-crud-real-estate`.
- **Portal (`daph`)**:
  - Generates `/tmp/daph-config.json` and `/tmp/daph-security-headers.conf` at container start from `API_URL`, `KEYCLOAK_AUTHORITY`, `ASSIST_URL`, `AUTH_URL`, `CRUD_URL`, `INCIDENTS_URL`, `CHANNEX_URL`, and `BRAND_*`.
  - Serves `/daph.lic` from `./licenses/daph.lic` and static brand assets from `./brand/`.

## 3. Authentication and Token Exchange Flow

1. **Centralized identity in `fbmcp-a`**: Every backend service (`fbmcp-c`, `fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`, `fbmcp-query`, `fbmcp-admin`, `fbmcp-houses-mcp`, `fbmcp-assist`) delegates token validation and RFC 8693 token exchange to `fbmcp-a` (`Auth__ServiceUrl`, shared `Auth__ServiceSecret`). None of them call Keycloak directly.
2. **Audience boundaries**:
   - `daph` signs in via Keycloak client `fbmcp-portal` (PKCE S256). Tokens include audiences `fbmcp-c`, `fbmcp-assist`, and `fbmcp-crud`. `daph` also calls `fbmcp-a` `/v1` directly from the browser (CORS allowed for `DAPH_URL` and `PORTAL_URLS`).
   - External MCP clients sign in via `fbmcp-mcp-client` (PKCE S256). Tokens carry audience `fbmcp-mcp`, and optionally `fbmcp-admin` when the `fbmcp-admin` scope is requested.
   - `fbmcp-a` has `standard.token.exchange.enabled=true` and audience mappers for `fbmcp-a`, `fbmcp-mcp`, `fbmcp-c`, `fbmcp-assist`, and `fbmcp-crud` so exchanged tokens retain the user's `fbmcp-a` client roles (`viewer`, `operator`, `admin`).
3. **Multi-stack auth sharing**: One auth deployment can serve multiple application stacks by listing additional portal URLs in `PORTAL_URLS` (used by `keycloak-sync` for `fbmcp-portal` redirect URIs/origins and by `fbmcp-a` for CORS).

## 4. Headless Mode, Branding, and Licensing

- **Headless mode**: Layering `docker-compose.headless.yml` sets `Monitoring__Headless=true` on `fbmcp-c`, replaces portal/alert URLs with `HEADLESS_PORTAL_URL` / `HEADLESS_ALERT_LINK_TEMPLATE` and `OEM_CORS_ORIGIN`, and moves `daph` to `--profile headed`. Setting `FBMCP_HEADLESS_CLIENT_SECRET` in the auth stack causes `keycloak-sync` to provision the `fbmcp-headless` confidential `client_credentials` client with audiences `fbmcp-c`, `fbmcp-crud`, `fbmcp-mcp`, and `fbmcp-admin` and role `FBMCP_HEADLESS_ROLE` (default `operator`).
- **Branding**: The same `BRAND_*` variables and `./brand/` asset directory drive both `daph/entrypoint.sh` (portal UI config and CSP) and `keycloak/entrypoint.sh` (Keycloak login theme CSS, JS logo/favicon, and titles).
- **Licensing**: `./licenses/` is mounted read-only at `/licenses` in `fbmcp-c`, `daph`, and `fbmcp-w`. Release bundles built by CI exclude `.lic` files and fail the build if any `.lic` file or `seedHex` key is detected.
