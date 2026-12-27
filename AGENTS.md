# Agent Instructions (`fbmcp-docker`)

Mandatory rules for any agent reading, modifying, or documenting this repository.

## Documentation Rules

1. **Code and configuration are the sole source of truth**: Every documented service, port, network, volume, environment variable, default value, script flag, and behavior must come directly from the actual Compose files, Dockerfiles, scripts, SQL files, Caddyfile, Keycloak configs, and GitHub workflows in this repository. Never infer behavior from assumptions or stale comments.
2. **Document only implemented behavior**: Never write roadmaps, future plans, placeholders, or unimplemented items. Do not use `TODO`, `TBD`, `FIXME`, `planned`, `future`, `coming soon`, or `left for later`.
3. **Writing style**: Keep prose technical, simple, direct, and grounded. Do not use marketing language or rhetorical padding (never use phrases such as "not only ... but also ...", "seamlessly", "leverages", or "empowers").
4. **Documentation structure**:
   - `README.md`: Flat, starter-friendly overview with quick startup commands and a link to `index.md`. Detailed technical content belongs in `docs/`.
   - `index.md`: Must list every Markdown document in the repository with a relative link and a one-sentence purpose. Update `index.md` whenever a document is added, renamed, or removed.
   - `docs/architecture.md`: Internal architecture of `fbmcp-docker`.
   - `docs/system-architecture.md`: Suite-wide topology orchestrated by `fbmcp-docker`.
   - `docs/features/<feature>.md`: One document per implemented feature.
5. **Keep docs synchronized with changes**: When modifying any Compose file, Dockerfile, entrypoint, preflight script, SQL script, Caddyfile, Keycloak config, or operational script, update the corresponding document(s) in `docs/` and verify `index.md`.
6. **No documents in code comments.** Never name, link to, or cite a documentation file (`*.md`) in a code comment, docstring, or configuration-file comment. Write the reason in the comment itself. When you edit a comment that names one, remove the reference. Files the program reads or packages at run time are not documentation files.

## Repository Layout

- `docker-compose.yml` — Application stack (databases, APIs, MCP servers, AI assistant, ML engine, portal, agent, optional Caddy proxy).
- `docker-compose.auth.yml` — Standalone authentication stack (`keycloak-postgres`, `keycloak`, `keycloak-sync`, `fbmcp-a`).
- `docker-compose.headless.yml` — Compose override for headless monitoring mode (`Monitoring__Headless=true`, `daph` gated behind `--profile headed`).
- `docker-compose.real-estate.yml`, `docker-compose.auth.real-estate.yml` — Overrides for the real-estate cloud: its service list and its own sign-in.
- `.env.example`, `.env.auth.example` — Environment variable templates for application and auth stacks.
- `components.json` — Release version, container registry, and pinned component tags for CI/release builds.
- `daph/`, `fbmcp-a/`, `fbmcp-admin/`, `fbmcp-assist/`, `fbmcp-c/`, `fbmcp-crud/`, `fbmcp-houses-mcp/`, `fbmcp-query/`, `fbmcp-reviews/`, `fbmcp-w/` — Multi-arch Dockerfiles and container entrypoints/configs.
- `proxy/Caddyfile`, `proxy/sites/` — Caddy 2.10 reverse proxy site definitions and security headers; `sites/` holds the sites of services an area may leave out.
- `preflight/` — `check.sh` (app stack) and `auth-check.sh` (auth stack) startup validation scripts.
- `postgres/` — `app-role.sql` and `create-db.sql` idempotent database and non-superuser role provisioning scripts.
- `keycloak/` — `fbmcp-realm.json`, `entrypoint.sh`, `sync-realm.sh`, and `theme/daph/`.
- `scripts/` — `_common.sh`, `check-review-model.sh`, `save-review-models.sh`, `deploy-auth.sh`, `deploy-module.sh`, `reset-and-ingest.sh`, `seed.py`, `seed-real-estate.py`, `set-env.sh`, `set-llm-allowed-hosts.sh`.
- `brand/` — Optional custom brand assets (logos, favicon, font file) mounted into `daph` and `keycloak`.
- `licenses/` — Issued `.lic` license files mounted read-only into `fbmcp-c`, `daph`, and `fbmcp-w` (never committed).
- `input/` — Host input directory mounted into `fbmcp-w` at `/data/input`.
- `.github/workflows/` — `ci.yml` (multi-arch image build + offline archive + compose bundle) and `release.yml` (version validation, GHCR manifest push, GitHub Release creation), and `review-models.yml` (the two review model images).

## Format and Lint

- Run `scripts/lint.sh --fix` after every change; `scripts/lint.sh` must pass. The release pipeline runs it as the `lint` job, and `.githooks/pre-commit` runs it before a commit in clones where `git config core.hooksPath .githooks` is set.
- The same `scripts/lint.sh` is used in every repository of the suite, with fixed tool versions. It skips vendored and generated files.

## Common Commands

Validate Compose syntax:

```bash
docker compose config -q
docker compose -f docker-compose.auth.yml config -q
docker compose -f docker-compose.yml -f docker-compose.headless.yml config -q
docker compose -f docker-compose.yml -f docker-compose.real-estate.yml --profile proxy config -q
docker compose -f docker-compose.auth.yml -f docker-compose.auth.real-estate.yml config -q
```

Start or rebuild stacks:

```bash
docker compose -p fbmcp-auth -f docker-compose.auth.yml up -d --build
docker compose up -d --build
docker compose --profile proxy up -d
docker compose -f docker-compose.yml -f docker-compose.headless.yml up -d
```

Operational scripts:

```bash
./scripts/deploy-auth.sh
./scripts/deploy-module.sh <module> [stack ...]
./scripts/reset-and-ingest.sh [options] [stack ...]
./scripts/set-env.sh <stack> <service> KEY=VALUE
./scripts/set-llm-allowed-hosts.sh --show
```

## Safety Constraints

- Never commit `.env`, `sources.env`, private keys (`seedHex`, `INTEGRITY_SIGNING_KEY`), or `.lic` files.
- Keep `cap_drop: [ALL]` and `security_opt: ["no-new-privileges:true"]` on every service, adding only the minimum required capabilities (`CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `SETGID`, `SETUID` for PostgreSQL; `NET_BIND_SERVICE` for Caddy).
- Keep all base images pinned by SHA-256 digest in Compose files and Dockerfiles.
