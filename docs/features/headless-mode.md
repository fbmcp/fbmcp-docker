# Headless Monitoring Mode (`docker-compose.headless.yml`)

`docker-compose.headless.yml` is a Compose override file that runs the monitoring backend (`fbmcp-c`, `fbmcp-w`, `fbmcp-crud-monitoring`, `fbmcp-query`, `fbmcp-admin`, `fbmcp-ml`, `fbmcp-assist`) without starting the `daph` portal container or requiring `daph.lic`.

## Override Changes

When layered on top of `docker-compose.yml`, `docker-compose.headless.yml` applies three changes:

1. **`fbmcp-c` environment overrides**:
   - `Monitoring__Headless: "true"`
   - `Alerts__PortalBaseUrl: ${HEADLESS_PORTAL_URL:-}`
   - `Alerts__AlertLinkTemplate: ${HEADLESS_ALERT_LINK_TEMPLATE:-}`
   - `Cors__Origins__0: ${OEM_CORS_ORIGIN:-}`
2. **`fbmcp-crud-monitoring` environment overrides**:
   - `Incidents__PortalBaseUrl: ${HEADLESS_PORTAL_URL:-}`
   - `Cors__Origins__0: ${OEM_CORS_ORIGIN:-}`
3. **`daph` profile gating**:
   - Assigns `profiles: ["headed"]` to `daph` so it is excluded from default startup unless `--profile headed` is explicitly passed.

## Headless Keycloak Client (`fbmcp-headless`)

For machine-to-machine (CI/CD, MCP, automated triage) access without interactive user login, set `FBMCP_HEADLESS_CLIENT_SECRET` in the auth stack `.env`. On startup, `keycloak/sync-realm.sh`:

- Creates (or updates) confidential client `fbmcp-headless` in realm `fbmcp` with `serviceAccountsEnabled=true`, `standardFlowEnabled=false`, `implicitFlowEnabled=false`, and `directAccessGrantsEnabled=false`.
- Adds four `oidc-audience-mapper` protocol mappers to access tokens: `fbmcp-c`, `fbmcp-crud`, `fbmcp-mcp`, and `fbmcp-admin`.
- Assigns the `fbmcp-a` client role named by `FBMCP_HEADLESS_ROLE` (default `operator`) to `fbmcp-headless`'s service account user.

If `FBMCP_HEADLESS_CLIENT_SECRET` is empty, `fbmcp-headless` is not created.

## Running Headless vs. Parallel Mode

- **Headless only (no `daph`)**:
  ```bash
  docker compose -f docker-compose.yml -f docker-compose.headless.yml up -d
  ```
- **Headless override with `daph` also started**:
  ```bash
  docker compose -f docker-compose.yml -f docker-compose.headless.yml --profile headed up -d
  ```
- **Portal + headless clients in parallel**: Run `docker-compose.yml` directly (without `docker-compose.headless.yml`), optionally setting `OEM_CORS_ORIGIN` and `HEADLESS_ALERT_LINK_TEMPLATE` in the app `.env` and `FBMCP_HEADLESS_CLIENT_SECRET` in the auth `.env`.
