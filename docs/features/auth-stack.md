# Auth Stack (`docker-compose.auth.yml`)

`docker-compose.auth.yml` deploys Keycloak, its PostgreSQL database, the realm synchronization job, and `fbmcp-a` as an independent Compose project (`-p fbmcp-auth`). It can run on the same host as an application stack or on a separate host, serving one or more application stacks over `KEYCLOAK_URL` and `FBMCP_AUTH_URL`.

## Services

| Service | Image / Build | Ports | Networks | Purpose |
|---|---|---|---|---|
| `preflight` | `postgres:17` | — | `none` | Runs `preflight/auth-check.sh` and exits. Blocks startup on default/short secrets, non-`https://` URLs, or missing `KEYCLOAK_PROXY_HEADERS=xforwarded`. |
| `keycloak-postgres` | `postgres:17` | — | `kcdata` (internal) | Stores Keycloak's `keycloak` database in volume `kcdata`. |
| `keycloak` | `quay.io/keycloak/keycloak:26.4` | `${AUTH_BIND_ADDRESS:-0.0.0.0}:${KEYCLOAK_PORT:-8080}:8080` | `kcdata`, `auth` | Runs `keycloak/entrypoint.sh` -> `kc.sh start --import-realm` in production mode (`KC_CACHE=local`, `KC_HTTP_ENABLED=true`, `KC_HEALTH_ENABLED=true`, `KC_HOSTNAME_BACKCHANNEL_DYNAMIC=true`). Healthcheck checks `http://127.0.0.1:9000/health/ready` via `/dev/tcp` with `start_period: 60s`. |
| `keycloak-sync` | `quay.io/keycloak/keycloak:26.4` | — | `auth` | Runs `keycloak/sync-realm.sh` via `kcadm.sh` after `keycloak` is healthy, then exits. |
| `fbmcp-a` | `../fbmcp-a` (`fbmcp-a/Dockerfile`) | `${AUTH_BIND_ADDRESS:-0.0.0.0}:${FBMCP_AUTH_PORT:-5120}:5120` | `auth` | Centralized JWT verification, RFC 8693 token exchange, and user/role API. Healthcheck: `curl -fsS http://127.0.0.1:5120/health`. |

## Network and Binding Model

- **`kcdata` (`internal: true`)**: Isolates `keycloak-postgres` so only `keycloak` can reach it.
- **`auth`**: Carries internal traffic between `keycloak`, `keycloak-sync`, and `fbmcp-a`:
  - `fbmcp-a` uses the public `Keycloak__Authority` (`${KEYCLOAK_URL}/realms/fbmcp`) as the expected issuer, while fetching OIDC discovery, token endpoint, and Admin API internally over `http://keycloak:8080` (`Keycloak__RequireHttpsMetadata=false`).
- **Host port binding**: Both `KEYCLOAK_PORT` (`8080`) and `FBMCP_AUTH_PORT` (`5120`) bind to `${AUTH_BIND_ADDRESS:-0.0.0.0}` so application stacks on other hosts can proxy to them (`KEYCLOAK_UPSTREAM`, `FBMCP_AUTH_UPSTREAM`).
- **Admin console isolation**: Caddy blocks `/admin*` and `/realms/master*` on `KEYCLOAK_URL`. `keycloak` sets `KC_HOSTNAME_ADMIN=${KEYCLOAK_ADMIN_URL:-http://localhost:${KEYCLOAK_PORT:-8080}}`, and `keycloak-sync` updates `realms/master` `attributes.frontendUrl` to match so administrators access `/admin` directly on the auth host.

## Multi-Stack Sharing

A single auth deployment can serve multiple application stacks:

- Set `DAPH_URL` to the primary portal URL and `PORTAL_URLS` to a comma-separated list of additional portal URLs.
- `keycloak-sync` adds every URL in `DAPH_URL` and `PORTAL_URLS` to `fbmcp-portal`'s `redirectUris` (`<url>/*`) and `webOrigins` (`<url>`).
- `fbmcp-a` receives `Cors__Origins__0=${DAPH_URL}` and `Cors__Origins__1=${PORTAL_URLS}` so all portals can call `/v1` from the browser.
- `fbmcp-a` receives `Access__SeparateUsers=${SEPARATE_USERS:-false}` ([separate-users.md](./separate-users.md)).
- Every application stack shares the same `FBMCP_AUTH_SERVICE_SECRET` with `fbmcp-a`.

## Usage

```bash
cp .env.auth.example .env
# Populate secrets and https:// URLs in .env
docker compose -p fbmcp-auth -f docker-compose.auth.yml up -d --build
```

Or use `./scripts/deploy-auth.sh` to run the same Compose project from the repository directory.
