# Preflight Checks (`preflight/check.sh`, `preflight/auth-check.sh`)

Both `docker-compose.yml` and `docker-compose.auth.yml` run a one-shot `preflight` service before PostgreSQL starts. Each preflight container uses the pinned `postgres:17` image with `network_mode: none`, `read_only: true`, `mem_limit: 64m`, and `x-hardened`. If any check fails, the script prints every failure to stderr and exits `1`, preventing dependent services from starting.

## Secret Validation Rule

Both scripts apply the same `secret` check to each secret variable:

1. Fails if the value equals the published default or contains the substring `change-me`.
2. Fails if the string length is less than the required minimum length.

## Application Stack Checks (`preflight/check.sh`)

### Secrets Checked

| Variable | Rejected Default | Minimum Length |
|---|---|---|
| `POSTGRES_PASSWORD` | `fbmcpc` | 16 |
| `FBMCP_AUTH_SERVICE_SECRET` | `fbmcp-auth-dev-secret-change-me` | 32 |
| `FBMCP_REPORT_SECRET` | `fbmcp-report-dev-secret-change-me` | 32 |
| `FBMCP_ML_SECRET` | `fbmcp-ml-dev-secret-change-me` | 32 |
| `FBMCPC_DB_PASSWORD` | `fbmcpc_app` | 16 |
| `FBMCP_CRUD_DB_PASSWORD` | `fbmcp_crud_app` | 16 |
| `FBMCP_AUDIT_KEY` | `""` (also rejects `change-me`) | 32 |

### URLs Checked

Must start with `https://`:
- Required: `DAPH_URL`, `KEYCLOAK_URL`, `FBMCP_AUTH_URL`, `FBMCPC_URL`, `FBMCP_QUERY_URL`, `FBMCP_ADMIN_URL`, `FBMCP_ASSIST_URL`, `FBMCP_HOUSES_URL`.
- Optional (validated only when non-empty): `FBMCP_CRUD_URL`, `FBMCP_INCIDENTS_URL`.
- With `FBMCP_AREA=real-estate` (set by `docker-compose.real-estate.yml`), `FBMCP_CRUD_URL` is required and `FBMCP_ADMIN_URL` is not checked.

## Auth Stack Checks (`preflight/auth-check.sh`)

### Secrets Checked

| Variable | Rejected Default | Minimum Length |
|---|---|---|
| `KEYCLOAK_DB_PASSWORD` | `keycloak` | 16 |
| `KEYCLOAK_ADMIN_PASSWORD` | `admin` | 16 |
| `FBMCP_AUTH_CLIENT_SECRET` | `fbmcp-a-dev-secret-change-me` | 32 |
| `FBMCP_AUTH_SERVICE_SECRET` | `fbmcp-auth-dev-secret-change-me` | 32 |

### URLs and Proxy Header Checked

- `DAPH_URL`, `KEYCLOAK_URL`, and `FBMCP_AUTH_URL` must start with `https://`.
- `KEYCLOAK_PROXY_HEADERS` must equal `xforwarded`.
