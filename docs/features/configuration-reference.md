# Configuration Reference

Environment variables read by `docker-compose.yml`, `docker-compose.auth.yml`, and `docker-compose.headless.yml`. Defaults shown are the Compose fallback values; preflight scripts reject default secrets and non-`https://` public URLs.

## 1. Image and Build Variables

| Variable | Default | Used By | Purpose |
|---|---|---|---|
| `FBMCP_REGISTRY` | `ghcr.io/fbmcp` | App & Auth stacks | Container registry prefix for all `fbmcp-*` and `daph` images. |
| `FBMCP_VERSION` | `dev` | App & Auth stacks | Image tag for all `fbmcp-*` and `daph` images. |
| `INTEGRITY_SIGNING_KEY` | — (required for `daph` build) | `daph` build secret | Signing key passed as BuildKit secret `integrity_signing_key`. |
| `INTEGRITY_KEY_ID` | — | `daph` build secret | Key identifier passed as BuildKit secret `integrity_key_id`. |

## 2. Application Stack Secrets and Databases (`docker-compose.yml`)

| Variable | Compose Default | Preflight Rule | Purpose |
|---|---|---|---|
| `POSTGRES_USER` | `fbmcpc` | — | PostgreSQL superuser for `postgres` and DB init jobs. |
| `POSTGRES_PASSWORD` | `fbmcpc` | Non-default, >= 16 chars | PostgreSQL superuser password. |
| `POSTGRES_DB` | `fbmcpc` | — | Main `fbmcp-c` database name. |
| `FBMCPC_DB_USER` | `fbmcpc_app` | — | Non-superuser role for `fbmcp-c`. |
| `FBMCPC_DB_PASSWORD` | `fbmcpc_app` | Non-default, >= 16 chars | Password for `FBMCPC_DB_USER`. |
| `FBMCP_CRUD_DB_USER` | `fbmcp_crud_app` | — | Non-superuser role for `fbmcp_crud_real_estate` and `fbmcp_crud_monitoring`. |
| `FBMCP_CRUD_DB_PASSWORD` | `fbmcp_crud_app` | Non-default, >= 16 chars | Password for `FBMCP_CRUD_DB_USER`. |
| `FBMCP_AUTH_SERVICE_SECRET` | `fbmcp-auth-dev-secret-change-me` | Non-default, >= 32 chars | Shared secret sent to `fbmcp-a` (`Auth__ServiceSecret`). Must match auth stack. |
| `FBMCP_REPORT_SECRET` | `fbmcp-report-dev-secret-change-me` | Non-default, >= 32 chars | Shared secret between `fbmcp-c` and `fbmcp-assist` for `/internal/v1/report-summary`. |
| `FBMCP_ML_SECRET` | `fbmcp-ml-dev-secret-change-me` | Non-default, >= 32 chars | Shared secret between `fbmcp-c` and `fbmcp-ml` (`Ml__Secret` / `FBMCP_ML_API_TOKEN`). |
| `FBMCP_AUDIT_KEY` | `docker-dev-audit-key-change-me-in-production-0123456789` | Non-default, >= 32 chars | HMAC key for `fbmcp-w` audit records. |

### PostgreSQL Tuning Variables

| Variable | Default |
|---|---|
| `POSTGRES_MEMORY` / `POSTGRES_CPUS` | `4g` / `1.0` |
| `POSTGRES_SHARED_BUFFERS` | `2GB` (`.env.example`: `1GB`) |
| `POSTGRES_MAX_WAL_SIZE` | `48GB` (`.env.example`: `8GB`) |
| `POSTGRES_MAX_LOCKS` | `512` |
| `POSTGRES_CHECKPOINT_TIMEOUT` | `30min` |
| `POSTGRES_WAL_COMPRESSION` | `lz4` |
| `POSTGRES_SYNCHRONOUS_COMMIT` | `off` |
| `POSTGRES_WAL_BUFFERS` | `128MB` |

## 3. Public URLs, Ports, and Networking (`docker-compose.yml`)

| Variable | Default | Purpose |
|---|---|---|
| `BIND_ADDRESS` | `127.0.0.1` | Host interface for published application ports. |
| `EDGE_SUBNET` | `172.30.80.0/24` | Fixed IPAM subnet for `edge` network. |
| `PROXY_ADDRESS` | `172.30.80.10` | Fixed IP of `proxy` on `edge`; trusted by `fbmcp-c` for `X-Forwarded-For`. |
| `DAPH_PORT` / `DAPH_URL` | `4200` / `https://...` (required) | Portal host port and public HTTPS URL. |
| `FBMCPC_PORT` / `FBMCPC_URL` | `5080` / `https://...` (required) | `fbmcp-c` host port and public HTTPS URL. |
| `KEYCLOAK_PORT` / `KEYCLOAK_URL` | `8080` / `https://...` (required) | Keycloak port and public HTTPS URL (must match auth stack). |
| `KEYCLOAK_UPSTREAM` | `http://127.0.0.1:${KEYCLOAK_PORT:-8080}` | Upstream target Caddy uses for `{$KEYCLOAK_URL}`. |
| `FBMCP_AUTH_PORT` / `FBMCP_AUTH_URL` | `5120` / `https://...` (required) | `fbmcp-a` port and public HTTPS URL (must match auth stack). |
| `FBMCP_AUTH_UPSTREAM` | `http://127.0.0.1:${FBMCP_AUTH_PORT:-5120}` | Upstream target Caddy uses for `{$FBMCP_AUTH_URL}`. |
| `FBMCP_AUTH_SERVICE_URL` | `${FBMCP_AUTH_URL}` | Optional internal URL backend containers use to reach `fbmcp-a` (e.g. `http://host.docker.internal:5120`). |
| `FBMCP_QUERY_PORT` / `FBMCP_QUERY_URL` | `5090` / `https://...` (required) | `fbmcp-query` host port and public HTTPS URL. |
| `FBMCP_ADMIN_PORT` / `FBMCP_ADMIN_URL` | `5110` / `https://...` (required) | `fbmcp-admin` host port and public HTTPS URL. |
| `FBMCP_ASSIST_PORT` / `FBMCP_ASSIST_URL` | `5100` / `https://...` (required) | `fbmcp-assist` host port and public HTTPS URL. |
| `FBMCP_HOUSES_PORT` / `FBMCP_HOUSES_URL` | `5140` / `https://...` (required) | `fbmcp-houses-mcp` host port and public HTTPS URL. |
| `FBMCP_CRUD_PORT` / `FBMCP_CRUD_URL` | `5130` / `""` (optional HTTPS) | `fbmcp-crud-real-estate` port and public URL. Non-empty enables My houses in `daph` and `fbmcp-houses-mcp` in `fbmcp-assist`. |
| `FBMCP_INCIDENTS_PORT` / `FBMCP_INCIDENTS_URL` | `5131` / `""` (optional HTTPS) | `fbmcp-crud-monitoring` port and public URL. Non-empty enables Incident management in `daph` and auto-incidents in `fbmcp-c`. |
| `SEPARATE_USERS` | `false` | `true`: the users are strangers to each other ([separate-users.md](./separate-users.md)). Read by both stacks. |
| `FBMCPC_MONITORING` | `true` | `false`: no alerts, traces or service map in `fbmcp-c`. |

## 4. Feature, AI, Agent, and Integration Variables (`docker-compose.yml`)

| Variable | Default | Purpose |
|---|---|---|
| `FBMCPC_INGEST_WRITERS` | `4` | Concurrent ingest writer count in `fbmcp-c`. |
| `FBMCPC_SANDBOX` | `true` | Enables workflow sandbox in `fbmcp-c`. |
| `FBMCPC_AUTO_REPORTS` | `true` | Enables automatic reports in `fbmcp-c`. |
| `FBMCP_ML_BASE_URL` | `http://fbmcp-ml:5250` | ML service URL for `fbmcp-c` (empty disables ML endpoints). |
| `LLM_PROVIDER` | `openai` | `openai` (any OpenAI-compatible server) or `anthropic`. |
| `LLM_BASE_URL`, `LLM_MODEL`, `LLM_API_KEY` | `""` | OpenAI-compatible server URL, model name, and optional API key. |
| `ANTHROPIC_API_KEY` | `""` | API key when `LLM_PROVIDER=anthropic`. |
| `LLM_ALLOWED_HOSTS` | `host.docker.internal` | Comma-separated hostnames permitted for admin-configured LLMs in `fbmcp-assist`. |
| `LLM_MAX_OUTPUT_TOKENS` | `12000` | Maximum response tokens per `fbmcp-assist` answer. |
| `LLM_TIMEOUT` | `00:10:00` | Timeout per `fbmcp-assist` answer (`hh:mm:ss`). |
| `FBMCP_INSTANCE_ID` | `docker-agent-01` | Bundled `fbmcp-w` agent ID. |
| `FBMCP_API_TOKEN` | `""` | Bundled `fbmcp-w` bearer token (empty keeps agent off). |
| `FBMCP_WORKFLOWS` | `unhandled-exceptions,exceptions,errors,warnings,reboots,dispense-errors,deposit-errors` | Comma-separated workflow IDs synced by `fbmcp-w`. |
| `FBMCP_SEGMENT_WINDOW` | `16` | `fbmcp-w` segment window size. |
| `FBMCP_API_HOSTS`, `FBMCP_HTTP_API_HOSTS`, `FBMCP_DB_HOSTS` | `""` | Comma-separated allowed API/HTTP/DB hosts for `fbmcp-w` sources. |
| `FBMCP_ALLOWED_ENV` | `""` | Comma-separated environment variable names from `./sources.env` exposed to `fbmcp-w` workflows. |
| `FBMCP_PLUGS` | `""` | Comma-separated plug names from `fbmcp-w/plugs.json` (`dubai-dld`, `abudhabi-adrec`, `agency-listings`). |
| `CHANNEX_BASE_URL`, `CHANNEX_API_KEY`, `CHANNEX_WEBHOOK_SECRET` | `https://staging.channex.io/api/v1/`, `""`, `""` | Channex booking platform integration for `fbmcp-crud-real-estate` and `daph` `frame-src`. |
| `CHANNEX_REVIEWS` | `false` | `true`: `fbmcp-crud-real-estate` reads guests' reviews and switches on Channex's reviews app for every connected house. |
| `REVIEW_SORT_URL`, `REVIEW_SORT_MODEL` | `""`, `""` | OpenAI-compatible server (without `/v1`) and model that sort reviews. Empty URL: reviews are shown unsorted. |
| `REVIEW_REPLY_URL`, `REVIEW_REPLY_MODEL` | `""`, `""` | Server and model that suggest replies and translate. Needs `REVIEW_SORT_URL`. Empty URL: no suggestions. |
| `REVIEW_WORKERS` | `1` | Reviews worked on at the same time (1 to 32). |
| `REVIEW_MODELS_VERSION` | `1.0.0` | Version of the images `fbmcp-reviews-sort` and `fbmcp-reviews-reply` ([review-models.md](./review-models.md)). |
| `COMPOSE_PROFILES` | `""` | Profiles, separated by commas, for `docker compose` commands without `--profile`, for example `proxy,reviews`. |
| `REVIEW_SORT_MEMORY`, `REVIEW_REPLY_MEMORY` | `5g`, `8g` | Memory limits of the two model servers. |
| `REVIEW_MODEL_CPUS`, `REVIEW_MODEL_THREADS` | `4`, `4` | CPU limit and threads of each model server. |
| `OEM_CORS_ORIGIN` | `""` | Additional CORS origin on `fbmcp-c`, `fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`, `fbmcp-assist` (and primary origin in headless mode). |
| `HEADLESS_PORTAL_URL`, `HEADLESS_ALERT_LINK_TEMPLATE` | `""` | Portal base URL and alert deep-link template used by `docker-compose.headless.yml` and `fbmcp-c` alerts. |
| `BRAND_PRESET`, `BRAND_NAME`, `BRAND_LOGO`, `BRAND_LOGO_DARK`, `BRAND_FAVICON`, `BRAND_ACCENT`, `BRAND_ACCENT_DARK`, `BRAND_FONT_FAMILY`, `BRAND_FONT_CSS`, `BRAND_FONT_FILE` | `""` | Shared branding variables for `daph` and `keycloak`. |

## 5. Auth Stack Variables (`docker-compose.auth.yml`)

| Variable | Compose Default | Preflight Rule | Purpose |
|---|---|---|---|
| `KEYCLOAK_ADMIN` | `admin` | — | Bootstrap Keycloak admin username. |
| `KEYCLOAK_ADMIN_PASSWORD` | `admin` | Non-default, >= 16 chars | Bootstrap admin password (also used by `keycloak-sync`). |
| `KEYCLOAK_DB_USER` | `keycloak` | — | PostgreSQL user for `keycloak-postgres`. |
| `KEYCLOAK_DB_PASSWORD` | `keycloak` | Non-default, >= 16 chars | PostgreSQL password for `keycloak-postgres`. |
| `FBMCP_AUTH_CLIENT_SECRET` | `fbmcp-a-dev-secret-change-me` | Non-default, >= 32 chars | Keycloak confidential client secret for `fbmcp-a`. |
| `FBMCP_AUTH_SERVICE_SECRET` | `fbmcp-auth-dev-secret-change-me` | Non-default, >= 32 chars | Shared secret required from calling services. |
| `DAPH_URL` | `http://localhost:4200` | `https://` | Primary portal URL (Keycloak redirect/origin + `fbmcp-a` CORS). |
| `PORTAL_URLS` | `""` | — | Comma-separated additional portal URLs sharing this auth stack. |
| `KEYCLOAK_URL` | `http://localhost:8080` | `https://` | Public Keycloak URL (`KC_HOSTNAME` and `fbmcp-a` issuer). |
| `FBMCP_AUTH_URL` | `""` | `https://` | Public `fbmcp-a` URL. |
| `KEYCLOAK_ADMIN_URL` | `http://localhost:${KEYCLOAK_PORT:-8080}` | — | Direct admin console URL (`KC_HOSTNAME_ADMIN` and master realm `frontendUrl`). |
| `KEYCLOAK_PROXY_HEADERS` | `""` | Must be `xforwarded` | Passed as `KC_PROXY_HEADERS` to Keycloak. |
| `AUTH_BIND_ADDRESS` | `0.0.0.0` | — | Host bind interface for `KEYCLOAK_PORT` (`8080`) and `FBMCP_AUTH_PORT` (`5120`). |
| `FBMCP_HEADLESS_CLIENT_SECRET` | `""` | — | When set, `keycloak-sync` provisions `fbmcp-headless` (`client_credentials`). |
| `FBMCP_HEADLESS_ROLE` | `operator` | — | `fbmcp-a` client role assigned to `fbmcp-headless` service account. |
| `KEYCLOAK_POSTGRES_MEMORY`, `KEYCLOAK_MEMORY`, `FBMCP_AUTH_MEMORY`, `FBMCP_AUTH_CPUS` | `512m`, `1536m`, `256m`, `0.25` | — | Resource limits for auth stack containers. |
