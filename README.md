# fbmcp-docker

Docker Compose orchestration, container build definitions, reverse proxy configuration, database provisioning, Keycloak realm synchronization, and operational scripts for deploying the `fbmcp-suite`.

Full documentation map: [index.md](./index.md).

## What This Repository Provides

- **Application stack (`docker-compose.yml`)**: Runs PostgreSQL 17, `fbmcp-c`, `daph`, `fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`, `fbmcp-query`, `fbmcp-admin`, `fbmcp-houses-mcp`, `fbmcp-assist`, `fbmcp-ml`, the bundled `fbmcp-w` agent, database role/database provisioning jobs, startup preflight validation, and an optional Caddy 2.10 reverse proxy (`--profile proxy`).
- **Auth stack (`docker-compose.auth.yml`)**: Runs an independent authentication deployment with `keycloak-postgres`, Keycloak 26.4 (with the branded `daph` login theme and `fbmcp` realm), `keycloak-sync`, `fbmcp-a`, and auth preflight validation.
- **Headless override (`docker-compose.headless.yml`)**: Runs the monitoring backend services with `Monitoring__Headless=true` and places `daph` behind the `headed` profile so the stack runs without the portal container or `daph.lic`.
- **Multi-arch container builds & CI release pipeline**: Dockerfiles for each service (`linux/amd64` and `linux/arm64`), `components.json` release manifest, and `.github/workflows/{ci,release}.yml`.
- **Operational scripts (`scripts/`)**: Module rebuild and per-stack redeployment, full data reset and workflow/sample seeding, environment variable updates, and `LLM_ALLOWED_HOSTS` management.

## Prerequisites

- Docker Engine with Docker Compose v2 and BuildKit enabled.
- For building from source: sibling checkouts of the repositories listed in `components.json` (`../fbme`, `../fbmp`, `../fbma`, `../fbmq`, `../fbmdr`, `../fbmcp-plugs`, `../fbmcp-w`, `../fbmcp-a`, `../fbmcp-c`, `../fbmcp-crud`, `../fbmcp-ml`, `../fbmcp-ai`, `../daph`) and build secrets `INTEGRITY_SIGNING_KEY` and `INTEGRITY_KEY_ID` for `daph`.
- Issued `.lic` license files placed in `./licenses/`.
- Non-default secrets and `https://` public URLs configured in `.env` (enforced by `preflight/check.sh` and `preflight/auth-check.sh`).

## Quick Start

### 1. Auth Stack

Copy `.env.auth.example` to `.env` on the auth host, populate all required secrets and `https://` URLs, and start the auth deployment:

```bash
cp .env.auth.example .env
# Edit .env with random secrets (openssl rand -hex 32) and https:// URLs
docker compose -p fbmcp-auth -f docker-compose.auth.yml up -d --build
```

### 2. Application Stack

Copy `.env.example` to `.env`, populate all required secrets and `https://` URLs (matching `KEYCLOAK_URL`, `FBMCP_AUTH_URL`, and `FBMCP_AUTH_SERVICE_SECRET` from the auth stack), and start the application stack:

```bash
cp .env.example .env
# Edit .env with random secrets, https:// URLs, and optional integrations
docker compose up -d --build
```

### 3. Application Stack with Caddy Reverse Proxy

Enable the `proxy` profile to expose all configured `https://` public URLs through Caddy on ports `80` and `443`:

```bash
docker compose --profile proxy up -d
```

### 4. Headless Monitoring Mode

Run the monitoring stack without `daph`:

```bash
docker compose -f docker-compose.yml -f docker-compose.headless.yml up -d
```

Include `daph` alongside the headless override by adding `--profile headed`.

## Format and Lint

```bash
scripts/lint.sh                        # check every source file (needs uv)
scripts/lint.sh --fix                  # fix what the tools can fix
git config core.hooksPath .githooks    # once per clone: run the check before every commit
```

## Documentation

See [index.md](./index.md) for the complete index of architecture guides, system topology, agent rules, and per-feature documentation under `docs/`.
