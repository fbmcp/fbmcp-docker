# Container Builds and Release Pipeline

## 1. Service Dockerfiles

All Dockerfiles build multi-arch (`linux/amd64`, `linux/arm64`) images using SHA-256-pinned base images and non-root runtime users:

| Service | Dockerfile | Build Stage(s) | Runtime Base & User | Key Build Details |
|---|---|---|---|---|
| `fbmcp-w` | `fbmcp-w/Dockerfile` | `dotnet/sdk:10.0-noble` + CMake/Ninja/Clang + `install-source-deps.sh` (libpq 17, DuckDB, ODBC, MariaDB, SQLite) | `dotnet/runtime-deps:10.0-noble`, `USER app` | Compiles `fbme`, `fbmp`, `fbma`, `fbmq`, `fbmdr` via `scripts/build-native.sh`; publishes `Fbmcp.Cli` NativeAOT (`-p:FbmcpAot=true`); publishes `fbmcp-plugs` into `/opt/fbmcp/plugs`; runs smoke test failing if `fbmcp version` reports `unavailable`. |
| `fbmcp-c` | `fbmcp-c/Dockerfile` | `dotnet/sdk:10.0-noble` | `dotnet/aspnet:10.0-noble`, `USER app` | Publishes `Fbmcp.Api` with `fbmcp_a` context; copies `/opt/fbmcp/fbmcp` and `/opt/fbmcp/runtimes` from `fbmcp_w` context into `/app/fbmcp-w/`; writes sandbox config `/app/fbmcp-w/fbmcp.json` and sets `Sandbox__FbmcpWPath=fbmcp-w/fbmcp`. |
| `daph` | `daph/Dockerfile` | `node:22-slim` | `nginxinc/nginx-unprivileged:1.27-alpine` (uid 101) | Runs `npm ci` and `REQUIRE_INTEGRITY_KEY=true npm run build` with BuildKit secrets `integrity_signing_key` (required) and `integrity_key_id`; runs `csp-hashes.mjs` to produce `/etc/nginx/csp-script-hashes`. |
| `fbmcp-a` | `fbmcp-a/Dockerfile` | `dotnet/sdk:10.0-noble` | `dotnet/aspnet:10.0-noble`, `USER app` | Publishes `src/Fbmcp.Auth`, exposes `5120`. |
| `fbmcp-crud-*` | `fbmcp-crud/Dockerfile` | `dotnet/sdk:10.0-noble` | `dotnet/aspnet:10.0-noble`, `USER app` | Parameterized by `ARG VERTICAL` and `ARG PROJECT` (`real-estate`/`Fbmcp.Crud.RealEstate.Api` or `monitoring`/`Fbmcp.Crud.Monitoring.Api`); copies `fbmcp_a`; exposes `5130`. |
| `fbmcp-query` | `fbmcp-query/Dockerfile` | `dotnet/sdk:10.0-noble` | `dotnet/aspnet:10.0-noble`, `USER app` | Copies `fbmcp_a` and `fbmcp_ai_shared`; publishes `src/Fbmcp.Query`; exposes `5090`. |
| `fbmcp-admin` | `fbmcp-admin/Dockerfile` | `dotnet/sdk:10.0-noble` | `dotnet/aspnet:10.0-noble`, `USER app` | Copies `fbmcp_a` and `fbmcp_ai_shared`; publishes `src/Fbmcp.Admin`; exposes `5110`. |
| `fbmcp-houses-mcp` | `fbmcp-houses-mcp/Dockerfile` | `dotnet/sdk:10.0-noble` | `dotnet/aspnet:10.0-noble`, `USER app` | Copies `fbmcp_a` and `fbmcp_ai_shared`; publishes `src/Fbmcp.Houses`; exposes `5140`. |
| `fbmcp-assist` | `fbmcp-assist/Dockerfile` | `dotnet/sdk:10.0-noble` | `dotnet/aspnet:10.0-noble`, `USER app` | Copies `fbmcp_a`, `fbmcp_ai_shared`, and `fbmcp_ai_domains` (`/domains/`); creates `/app/data` owned by `app:app`; exposes `5100`. |
| `fbmcp-reviews-sort`, `fbmcp-reviews-reply` | `fbmcp-reviews/Dockerfile` | `scratch` with one model file checked by SHA-256 | `ghcr.io/ggml-org/llama.cpp`, user `65534` | Not part of `ci.yml`; built by `review-models.yml` ([review-models.md](./review-models.md)). |
| `fbmcp-ml` | `../fbmcp-ml/Dockerfile` | Built directly from `../fbmcp-ml` | Python FastAPI (`5250`) | Defined in `docker-compose.yml` (`context: ../fbmcp-ml`). |

## 2. Release Manifest (`components.json`)

`components.json` pins the release version (`4.1.0`), target container registry (`ghcr.io/fbmcp`), and git tags for all 14 component repositories (`fbme`, `fbmp`, `fbma`, `fbmq`, `fbmdr`, `fbmcp-plugs`, `fbmcp-w`, `fbmcp-c`, `daph`, `fbmcp-ai`, `fbmcp-l`, `fbmcp-a`, `fbmcp-crud`, `fbmcp-ml`).

## 3. CI and Release Workflows (`.github/workflows/`)

### Trigger and Version Gate (`release.yml`)

Pushing a tag matching `v[0-9]+.[0-9]+.[0-9]+` triggers `release.yml`:

1. **`version` job**: Verifies that the pushed tag (without the leading `v`) matches `.version` in `components.json`. Stops when the review model images of `.reviewModels` are not in the registry.
2. **`ci` job**: Calls `.github/workflows/ci.yml` with `version` and `secrets: inherit`.
3. **`publish` job**:
   - Downloads `dist-*` artifacts and validates every filename follows `<component>-<VERSION>-<platform or name>.<ext>`.
   - Loads `fbmcp-docker-images-<VERSION>-linux-{x64,arm64}.tar.gz`, pushes per-arch tags (`<VERSION>-amd64`, `<VERSION>-arm64`) to `ghcr.io/fbmcp`, and creates multi-arch manifests (`<VERSION>`) with `docker buildx imagetools create` for the 11 images: `fbmcp-a`, `fbmcp-c`, `daph`, `fbmcp-query`, `fbmcp-admin`, `fbmcp-assist`, `fbmcp-houses-mcp`, `fbmcp-crud-real-estate`, `fbmcp-crud-monitoring`, `fbmcp-ml`, `fbmcp-w`.
   - Downloads all component release assets from every repository/tag in `components.json`.
   - Generates `fbmcp-docker-<VERSION>-SHA256SUMS.txt` and creates the GitHub Release with all assets and a release table.

### Image Build and Compose Bundle (`ci.yml`)

- **`images` job** (matrix: `ubuntu-24.04` -> `linux-x64`, `ubuntu-24.04-arm` -> `linux-arm64`):
  - Checks out each component repository at its `components.json` tag (using `FBMCP_REPOS_TOKEN` or `github.token`).
  - Validates `docker-compose.yml` and `docker-compose.auth.yml` via `docker compose config -q`.
  - Builds the 11 images with `INTEGRITY_SIGNING_KEY` and `INTEGRITY_KEY_ID` secrets, pulls `postgres`, `proxy`, `keycloak`, and `keycloak-postgres`, and saves all images into `dist/fbmcp-docker-images-<VERSION>-<platform>.tar.gz`.
- **`bundle` job**:
  - Strips `.services[].build` from `docker-compose.yml` and `docker-compose.auth.yml` with `yq` and replaces `${FBMCP_VERSION:-dev}` with `${FBMCP_VERSION:-<VERSION>}`.
  - Packages `keycloak/`, `proxy/Caddyfile`, `proxy/sites/`, `preflight/`, `postgres/app-role.sql`, `postgres/create-db.sql`, `docker-compose.real-estate.yml`, `docker-compose.auth.real-estate.yml`, `.env.example`, `.env.auth.example`, `components.json`, `INSTALL.md` (as `README.md`), `docs/features/{configuration-reference,separate-users,real-estate-cloud,review-models}.md`, `scripts/save-review-models.sh`, `brand/README.md`, `licenses/README.md`, and `input/.gitkeep` into `fbmcp-docker-<VERSION>-compose.tar.gz`.
  - Enforces safety checks: fails if `seedHex` appears anywhere in the bundle, if any `licenses/*.lic` file is present, if any `build:` block remains, or if `docker compose config -q` fails.

### Review Models (`review-models.yml`)

Pushing a tag `review-models-v[0-9]+.[0-9]+.[0-9]+` builds, checks and pushes the two review model images. It is separate from `release.yml` because the images are several gigabytes and rarely change.
