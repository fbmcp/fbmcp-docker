# Deployment and Seeding Scripts (`scripts/`)

The `scripts/` directory manages local multi-stack deployments across five named stacks (`monitoring`, `hotels`, `school`, `financial`, `real-estate`) plus the shared `auth` stack.

## Shared Helpers (`scripts/_common.sh`)

Sourced by the other scripts. Key defaults (all overridable via environment variables):

- `FBMCP_WORKSPACE`: `$HOME/Documents/GitHub/fbmcp-docker`
- `FBMCP_COMPOSE_DIR`: `$FBMCP_WORKSPACE/fbmcp-docker`
- `FBMCP_AUTH_COMPOSE`: `$FBMCP_COMPOSE_DIR/docker-compose.auth.yml`
- `FBMCP_STACKS_ROOT`: `$HOME/fbmcp-deploy/4.0.0`
- `FBMCP_AUTH_DIR`: `$FBMCP_STACKS_ROOT/fbmcp-auth`
- `FBMCP_L`: `$HOME/Documents/GitHub/fbmcp-l`
- `FBMCP_WORKFLOWS`: `$HOME/Documents/GitHub/fbmcp-workflows`
- `FBMCP_HOTEL_WORKFLOWS`: `$FBMCP_WORKFLOWS/hotels`
- `FBMCP_TAG`: `4.0.0-local`
- `FBMCP_REGISTRY`: `ghcr.io/fbmcp`
- `FBMCP_INTEGRITY_KEY_FILE`: `$FBMCP_L/integrity/keys/private/int-2026-01.key` (`FBMCP_INTEGRITY_KEY_ID=int-2026-01`)
- `FBMCP_WAIT_TIMEOUT`: `300` seconds

Stack folder and Compose project mappings:

| Stack Name | Folder under `FBMCP_STACKS_ROOT` | Compose Project |
|---|---|---|
| `monitoring` | `fbmcp-docker-4.0.0-compose` | `fbmcp-docker-400-compose` (owns `--profile proxy`) |
| `hotels` | `fbmcp-docker-400-hotels` | `fbmcp-docker-400-hotels` |
| `school` | `fbmcp-docker-400-school` | `fbmcp-docker-400-school` |
| `financial` | `fbmcp-docker-400-financial` | `fbmcp-docker-400-financial` |
| `real-estate` | `fbmcp-docker-400-real-estate` | `fbmcp-docker-400-real-estate` |

Provides readiness and maintenance functions: `require_docker` (auto-starts Docker Desktop on macOS), `ensure_auth`, `ensure_proxy`, `ensure_report_secret`, `ensure_ml_secret`, `save_version`, `fix_agent_network` (recreates `fbmcp-w` if its `container:<id>` network mode points to a replaced `fbmcp-c`), `wait_container`, `wait_healthy`, and `smoke_check` (verifies HTTP 200 on `DAPH_URL` and `FBMCPC_URL/health/ready` through Caddy).

## `scripts/deploy-auth.sh`

Rebuilds and recreates the `fbmcp-auth` project from `docker-compose.auth.yml`:

```bash
./scripts/deploy-auth.sh [extra docker compose up args]
```

## `scripts/deploy-module.sh`

Rebuilds one module's image(s) from source and recreates only those services in the specified stacks without touching Keycloak or data volumes:

```bash
./scripts/deploy-module.sh [--no-build] [-n] <module> [stack ...]
```

Module-to-service mapping:
- `daph` -> `daph`
- `fbmcp-c` -> `fbmcp-c fbmcp-w`
- `fbmcp-w`, `fbmcp-plugs` -> `fbmcp-w`
- `fbme`, `fbmp`, `fbma`, `fbmq`, `fbmdr` -> `fbmcp-w fbmcp-c`
- `fbmcp-ai` -> `fbmcp-query fbmcp-admin fbmcp-assist fbmcp-houses-mcp`
- `fbmcp-crud` -> `fbmcp-crud-real-estate fbmcp-crud-monitoring`
- `fbmcp-ml` -> `fbmcp-ml`
- `all` -> all 10 application images

Steps performed: loads `INTEGRITY_SIGNING_KEY` from `fbmcp-l` if unset, builds with `FBMCP_VERSION=$FBMCP_TAG`, ensures auth and Caddy are running, syncs all 8 `.lic` files from `fbmcp-l`, ensures `FBMCP_REPORT_SECRET` and `FBMCP_ML_SECRET` exist, updates `FBMCP_VERSION` in each stack's `.env`, recreates only services defined in each stack's compose file, runs `fix_agent_network`, waits for healthchecks, and runs `smoke_check`.

## `scripts/reset-and-ingest.sh`, `seed.py`, and `seed-real-estate.py`

Resets `fbmcp-c` tables, re-registers revision-1 workflows from `fbmcp-workflows`, mints a fresh `fbc_` agent token (365-day expiry), updates `FBMCP_API_TOKEN` and `FBMCP_WORKFLOWS` in `.env`, clears `<project>_agent_data`, restarts `fbmcp-w`, and waits for the first ingest cycle (timeout `INGEST_TIMEOUT`, default 900s):

```bash
./scripts/reset-and-ingest.sh [--no-restart] [--no-wait] [--no-sample] [-n] [stack ...]
```

- **`seed.py`**: Truncates `fbmcp-c` data tables (`run_*`, `runs`, `work_items`, `row_*`, `rule_rollup_1m`, `ingest_requests`, `source_cursors`, `sources`, `audit_*`, `dashboards`, `dashboard_shares`, `saved_filters`, `usage_events`, `portal_actions`, `alert_*`, `notification_deliveries`, `change_events`, `trace_spans`, `topology_edges`, `workflow_*`, `workflows`, `agents`, `agent_credentials`), deletes automatic reports (`WHERE cadence IS NOT NULL`) while preserving manual reports, licenses, `portal_users`, and Keycloak `kcdata`, injects `extract.match.globs` for multi-workflow file inputs, and inserts workflows and agent credentials.
- **`seed-real-estate.py`**: For `real-estate` (unless `--no-sample` is passed), queries non-service-account user IDs from `keycloak-postgres` (`realm = 'fbmcp'`) and populates `fbmcp_crud_real_estate` with 5 deterministic sample houses per owner (Dubai Marina, Thessaloniki, Koukaki, Yas Island, Gazi), 1 year of bookings/tenancies, ledger entries, and maintenance tasks.

## `scripts/set-env.sh`

Sets, unsets, or inspects environment variables for any service in `monitoring`, `hotels`, `school`, `financial`, `real-estate`, or `auth`. Always writes a timestamped `.env.bak-YYYYMMDD-HHMMSS` backup, warns if other services in the stack reference the same variable, and recreates the target container (unless `--no-restart` is passed):

```bash
./scripts/set-env.sh <stack> <service> KEY=VALUE [KEY=VALUE ...]
./scripts/set-env.sh <stack> <service> --unset KEY [KEY ...]
./scripts/set-env.sh <stack> <service> --show [KEY ...]
./scripts/set-env.sh <stack> <service> --vars
./scripts/set-env.sh <stack> --services
```

## `scripts/set-llm-allowed-hosts.sh`

Manages `LLM_ALLOWED_HOSTS` on `fbmcp-assist` across one or more app stacks (`--stack <name>` repeatable, default all app stacks), delegating updates and container recreation to `set-env.sh`:

```bash
./scripts/set-llm-allowed-hosts.sh --show
./scripts/set-llm-allowed-hosts.sh --add HOST [HOST ...] [--stack S]
./scripts/set-llm-allowed-hosts.sh --remove HOST [HOST ...] [--stack S]
./scripts/set-llm-allowed-hosts.sh --set HOST[,HOST ...] [--stack S]
```
