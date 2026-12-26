# Documentation Index

Complete map of documentation in `fbmcp-docker`.

## Root Documents

- [README.md](./README.md) — Starter overview, prerequisites, and quick startup commands for the auth, application, proxy, and headless stacks.
- [AGENTS.md](./AGENTS.md) — Mandatory rules for agents modifying code or documentation in this repository, plus repo layout and common commands.
- [index.md](./index.md) — Master index of all documentation files in this repository.

## Architecture Guides

- [docs/architecture.md](./docs/architecture.md) — Internal architecture of `fbmcp-docker`, covering Compose stacks, container hardening, networks, volumes, build contexts, preflight checks, PostgreSQL provisioning, Keycloak sync, Caddy proxy, and operational scripts.
- [docs/system-architecture.md](./docs/system-architecture.md) — End-to-end orchestration of the `fbmcp-suite`, detailing every service, port, network boundary, upstream/downstream dependency, token exchange flow, headless mode, branding, and licensing.

## Feature Documentation

- [docs/features/app-stack.md](./docs/features/app-stack.md) — Application stack services, dependencies, resource budgets, ports, healthchecks, and volume mounts in `docker-compose.yml`.
- [docs/features/auth-stack.md](./docs/features/auth-stack.md) — Standalone authentication deployment (`keycloak-postgres`, `keycloak`, `keycloak-sync`, `fbmcp-a`) in `docker-compose.auth.yml`.
- [docs/features/headless-mode.md](./docs/features/headless-mode.md) — Headless monitoring override in `docker-compose.headless.yml` and the optional `fbmcp-headless` Keycloak client.
- [docs/features/reverse-proxy.md](./docs/features/reverse-proxy.md) — Caddy 2.10 reverse proxy (`proxy/Caddyfile`), site routing, security headers, body size limits, and blocked paths.
- [docs/features/preflight-checks.md](./docs/features/preflight-checks.md) — Startup secret and URL validation in `preflight/check.sh` and `preflight/auth-check.sh`.
- [docs/features/database-provisioning.md](./docs/features/database-provisioning.md) — Non-superuser PostgreSQL role and per-service database provisioning via `postgres/app-role.sql` and `postgres/create-db.sql`.
- [docs/features/keycloak-realm-and-theme.md](./docs/features/keycloak-realm-and-theme.md) — Realm import (`keycloak/fbmcp-realm.json`), startup idempotent sync (`keycloak/sync-realm.sh`), and login theme injection (`keycloak/entrypoint.sh`).
- [docs/features/branding-and-licensing.md](./docs/features/branding-and-licensing.md) — Portal and Keycloak `BRAND_*` customization, `daph` runtime config/CSP generation, and `.lic` license mounting.
- [docs/features/container-builds-and-releases.md](./docs/features/container-builds-and-releases.md) — Multi-stage service Dockerfiles, BuildKit additional contexts and secrets, `components.json`, and GitHub Actions CI/release workflows.
- [docs/features/deployment-and-seeding-scripts.md](./docs/features/deployment-and-seeding-scripts.md) — Operational scripts in `scripts/` for multi-stack module deployment, auth redeployment, database reset and workflow/real-estate seeding, and `.env` management.
- [docs/features/configuration-reference.md](./docs/features/configuration-reference.md) — Complete reference of environment variables used by `docker-compose.yml`, `docker-compose.auth.yml`, `docker-compose.headless.yml`, and `scripts/`.
