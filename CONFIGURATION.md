<!-- Copyright (c) 2026 Ioannis Brant-Ioannidis -->
<!-- SPDX-License-Identifier: MIT -->

# fbmcp configuration reference

Every setting of every fbmcp component, in one place. It is written for people and for AI agents:
each component has the same sections, and each setting is one table row.

## How to read this file

- Each component starts with **Where settings go**: the files, environment variables and command-line options it reads, and which one wins.
- Each table has the same columns: **Setting**, **Type**, **Default**, **Values** (the allowed values or format) and **Meaning**.
- A dash (`-`) in **Default** means "not set". A dash in **Values** means any value of the type.
- Paths are relative to the setting's own file unless the row says otherwise.
- `X.Y.Z` is a version. `<platform>` is one of `linux-x64`, `linux-arm64`, `macos-arm64`, `macos-x64`, `windows-x64`.
- For .NET services (fbmcp-c, fbmcp-query, fbmcp-admin, fbmcp-assist), a setting `A:B:C` can also be set as the environment variable `A__B__C`,
  and a list item `A:B:0` as `A__B__0`. Environment variables win over `appsettings.json`.
- Secrets (passwords, keys, tokens) are marked **secret**. Never commit them.

## Contents

| # | Component | Repository | What it is |
|---|---|---|---|
| 1 | [The Docker stack](#1-the-docker-stack-fbmcp-docker) | fbmcp-docker | The `.env` of the compose project that runs everything. |
| 2 | [fbmcp-c](#2-fbmcp-c) | fbmcp-c | The API: control plane, data store, auth. |
| 3 | [daph](#3-daph) | daph | The web portal. |
| 4 | [fbmcp-w](#4-fbmcp-w) | fbmcp-w | The agent: extracts, parses and reports archives. |
| 5 | [fbme](#5-fbme) | fbme | Library: archive extraction (ZIP, CAB). |
| 6 | [fbmp](#6-fbmp) | fbmp | Library: log parsing and filtering. |
| 7 | [fbmdr](#7-fbmdr) | fbmdr | Library: reports (CSV, JSON, Excel, SQLite, DuckDB, HTTP). |
| 8 | [fbmcp-query](#8-fbmcp-query) | fbmcp-ai | MCP server beside fbmcp-c (HTTP). Also [fbmcp-admin](#fbmcp-admin), which configures the portal. |
| 9 | [fbmcp-assist](#9-fbmcp-assist) | fbmcp-ai | Backend of daph's AI mode. |
| 10 | [Local MCP servers](#10-local-mcp-servers-fbme-mcp-fbmp-mcp-fbmdr-mcp-fbmcp-w-mcp) | fbmcp-ai | fbme-mcp, fbmp-mcp, fbmdr-mcp, fbmcp-w-mcp (stdio). |
| 11 | [fbmcp-l](#11-fbmcp-l) | fbmcp-l | The license tool and token format. |
| 12 | [Licenses at a glance](#12-licenses-at-a-glance) | all | Where each product looks for its license. |
| 13 | [Build options](#13-build-options) | all | Settings that only apply when building from source. |

---

## 1. The Docker stack (fbmcp-docker)

**Where settings go:** `.env` next to `docker-compose.yml` (copy `.env.example`). Each variable is passed to one or more
services as the setting named in **Sets**. After a change: `docker compose up -d`.

### Images

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `FBMCP_REGISTRY` | string | `ghcr.io/fbmcp` | registry/namespace | Where the five fbmcp images are pulled from. |
| `FBMCP_VERSION` | string | `dev` (source checkout), `X.Y.Z` (release bundle) | `dev` or a release version | The image tag. `dev` is what `docker compose up --build` builds locally. |

### Ports

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `DAPH_PORT` | int | `4200` | 1-65535 | The portal's port on the host. |
| `FBMCPC_PORT` | int | `5080` | 1-65535 | fbmcp-c's port on the host. |
| `FBMCP_QUERY_PORT` | int | `5090` | 1-65535 | fbmcp-query's port on the host. |
| `FBMCP_ASSIST_PORT` | int | `5100` | 1-65535 | fbmcp-assist's port on the host. |
| `FBMCP_ADMIN_PORT` | int | `5110` | 1-65535 | fbmcp-admin's port on the host. |
| `KEYCLOAK_PORT` | int | `8080` | 1-65535 | Keycloak's port on the host. Also part of the default `KEYCLOAK_URL`. |
| `EDGE_SUBNET` | CIDR | `172.30.80.0/24` | a private subnet not used on the host | The subnet of the `edge` network, where the proxy and the public services meet. |
| `PROXY_ADDRESS` | IP address | `172.30.80.10` | an address in `EDGE_SUBNET` | The proxy's fixed address. fbmcp-c believes `X-Forwarded-For` only from it (`ForwardedHeaders:KnownProxies`), so its security log shows the real client address and nobody else can fake one. |
| `BIND_ADDRESS` | IP address | `127.0.0.1` | a host address (`127.0.0.1`, `10.0.0.5`) | Publish the ports above only on this address. Keep `127.0.0.1` behind the bundled proxy, so only the proxy is reachable from outside. The databases are never published. |

Before anything else starts, the one-shot `preflight` (`preflight/check.sh`) checks `.env`:
every secret must differ from its published default and be long enough (16 characters for passwords, 32 for client
secrets and the audit key), every public URL must be `https://`, and `KEYCLOAK_PROXY_HEADERS` must be `xforwarded`.
Otherwise the stack does not start, and `docker compose logs preflight` says what to change.

### Public URLs

The addresses that browsers and MCP clients use. Without them, everything works only on the machine that runs Docker
(`http://localhost`). Write each one without a trailing slash. The services still talk to each other over the compose
network; these settings change only what is handed to browsers and clients.

| Setting | Type | Default | Values | Meaning | Sets |
|---|---|---|---|---|---|
| `DAPH_URL` | URL | `http://localhost:<DAPH_PORT>` | `http(s)://host[:port]` | The portal. Allowed as a CORS origin and a sign-in redirect. | fbmcp-c and fbmcp-assist `Cors:Origins:0`, fbmcp-query `Mcp:PortalUrl`, the `fbmcp-portal` client's redirect URIs and web origins in the realm |
| `FBMCPC_URL` | URL | `http://localhost:<FBMCPC_PORT>` | same | fbmcp-c, as the portal calls it. | daph `apiUrl` |
| `KEYCLOAK_URL` | URL | `http://localhost:<KEYCLOAK_PORT>` | same | Keycloak. The issuer of every token is `<KEYCLOAK_URL>/realms/fbmcp`, and every service checks it. | Keycloak `KC_HOSTNAME`, every `Keycloak:Authority`, daph `auth.authority` |
| `FBMCP_QUERY_URL` | URL | `http://localhost:<FBMCP_QUERY_PORT>` | same | fbmcp-query, as MCP clients reach it (`/mcp` is added). | fbmcp-query `Mcp:PublicUrl` |
| `FBMCP_ADMIN_URL` | URL | `http://localhost:<FBMCP_ADMIN_PORT>` | same | fbmcp-admin, as MCP clients reach it (`/mcp` is added). | fbmcp-admin `Mcp:PublicUrl` |
| `FBMCP_ASSIST_URL` | URL | `http://localhost:<FBMCP_ASSIST_PORT>` | same | fbmcp-assist, as the portal calls it. | daph `assistUrl` |

A change to `DAPH_URL` reaches Keycloak through `keycloak-sync` on the next `docker compose up -d` (see Keycloak below).

### Reverse proxy (profile `proxy`)

`docker compose --profile proxy up -d` also starts Caddy (`proxy`), which serves each public URL above over HTTPS on
ports 80 and 443 and forwards it to its service. Its configuration is `proxy/Caddyfile`.

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `KEYCLOAK_PROXY_HEADERS` | enum | empty | empty, `xforwarded`, `forwarded` | Keycloak's `proxy-headers`: trust the proxy's headers for the browser's address and `https`. Set `xforwarded` with this profile or another proxy that sends `X-Forwarded-*`. Empty: not set. |

With this profile:

- Give every public URL its own `https://` host name (for example `portal.example.com`, `auth.example.com`). Two URLs on the same host name are one site to Caddy, and it refuses to start.
- Point each host name's DNS at the server and open ports 80 and 443. Caddy then gets and renews Let's Encrypt certificates by itself and keeps them in the volume `caddy_data`. For your own certificates, see the comment in `proxy/Caddyfile`.
- Keep `BIND_ADDRESS` at `127.0.0.1` (the default), so the services' own ports are not reachable from outside.
- Every site gets HSTS, `X-Content-Type-Options: nosniff` and a `Referrer-Policy`. The API sites are never shown in
  a frame. Request bodies are limited (33 MB for fbmcp-c, which takes agents' segments; 1-4 MB elsewhere).
- On `KEYCLOAK_URL`, the admin console (`/admin`) and the master realm answer 404. Manage Keycloak from the server
  itself at http://localhost:KEYCLOAK_PORT/admin: Keycloak serves the admin console and its sign-in only there. From
  another machine use an SSH tunnel with the same port on both ends (`ssh -L KEYCLOAK_PORT:127.0.0.1:KEYCLOAK_PORT`).

### PostgreSQL

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `POSTGRES_USER` | string | `fbmcpc` | - | PostgreSQL's superuser. Only the one-shot `fbmcpc-db` signs in with it. |
| `POSTGRES_PASSWORD` | string, **secret** | `fbmcpc` | - | The superuser's password. |
| `FBMCPC_DB_USER` | string | `fbmcpc_app` | - | fbmcp-c's own role: it owns the database `POSTGRES_DB` and its tables, but is not a superuser and cannot create roles or databases. `fbmcpc-db` creates it and hands it the database on every start (`postgres/app-role.sql`). |
| `FBMCPC_DB_PASSWORD` | string, **secret** | `fbmcpc_app` | - | Its password. Set again by `fbmcpc-db` on every start. |
| `POSTGRES_DB` | string | `fbmcpc` | - | Database name. |
| `POSTGRES_SHARED_BUFFERS` | size | `2GB` | PostgreSQL size (`512MB`, `2GB`) | `shared_buffers`. |
| `POSTGRES_MAX_WAL_SIZE` | size | `48GB` | PostgreSQL size | `max_wal_size`. Large values mean fewer checkpoints during bulk ingest. |
| `POSTGRES_CHECKPOINT_TIMEOUT` | duration | `30min` | PostgreSQL duration | `checkpoint_timeout`. |
| `POSTGRES_WAL_COMPRESSION` | enum | `lz4` | `off`, `pglz`, `lz4`, `zstd` | `wal_compression`. |
| `POSTGRES_SYNCHRONOUS_COMMIT` | enum | `off` | `on`, `off`, `local`, `remote_write`, `remote_apply` | `synchronous_commit`. `off` is faster; the last moments of writes can be lost on a crash. |
| `POSTGRES_WAL_BUFFERS` | size | `128MB` | PostgreSQL size | `wal_buffers`. |
| `POSTGRES_CPUS` | number | `1.0` | > 0 | CPU limit of the container. |

### Keycloak

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `KEYCLOAK_ADMIN` | string | `admin` | - | Admin console user. Created on the first start only. |
| `KEYCLOAK_ADMIN_PASSWORD` | string, **secret** | `admin` | - | Its password on the first start. After that, change it in the admin console and here together: `keycloak-sync` signs in with it. |
| `KEYCLOAK_DB_USER` | string | `keycloak` | - | The user of Keycloak's own PostgreSQL (`keycloak-postgres`). Set when its volume `kcdata` is created. |
| `KEYCLOAK_DB_PASSWORD` | string, **secret** | `keycloak` | - | That user's password. Set when the volume `kcdata` is created. |
| `FBMCP_MCP_CLIENT_SECRET` | string, **secret** | `fbmcp-mcp-dev-secret-change-me` | - | Secret of the Keycloak client `fbmcp-mcp` (fbmcp-query). Set in Keycloak by `keycloak-sync`. |
| `FBMCP_ASSIST_CLIENT_SECRET` | string, **secret** | `fbmcp-assist-dev-secret-change-me` | - | Secret of the Keycloak client `fbmcp-assist`. Set in Keycloak by `keycloak-sync`. |
| `FBMCP_ADMIN_CLIENT_SECRET` | string, **secret** | `fbmcp-admin-dev-secret-change-me` | - | Secret of the Keycloak client `fbmcp-admin`. Set in Keycloak by `keycloak-sync`. |

Keycloak runs in production mode (`start`) and keeps its data in its own PostgreSQL (`keycloak-postgres`, volume
`kcdata`, on a network only Keycloak reaches), so users, passwords and other changes made in its admin console
survive restarts and upgrades.

`keycloak-sync` runs on every `docker compose up`, once Keycloak is healthy (`keycloak/sync-realm.sh`). Keycloak
imports `keycloak/fbmcp-realm.json` only when the realm does not exist yet, so this applies these to the existing
realm, and changes nothing else:

- TLS required for external clients; brute-force protection (5 failures, then a growing wait up to 15 minutes);
  passwords of 12 characters or more, not the user name or email, not one of the last 5; access tokens for 5 minutes,
  sessions for 30 minutes idle and 10 hours at most; login and admin events kept for 90 days;
- every new user sets up a one-time password at the first sign-in;
- the `fbmcp-portal` redirect URIs and web origins, from `DAPH_URL` only;
- no password grant on the public clients `fbmcp-portal` and `fbmcp-mcp-client`;
- the optional client scope `fbmcp-admin` of `fbmcp-mcp-client`: only an MCP client that asks for it gets a token for
  fbmcp-admin, with the user's fbmcp-c roles in it;
- the three client secrets;

If it fails, `docker compose logs keycloak-sync` says why (usually a changed admin password).

Other changes to `keycloak/fbmcp-realm.json` apply only to a new installation. On an existing one, make them in the
admin console.

### fbmcp-c

| Setting | Type | Default | Values | Meaning | Sets |
|---|---|---|---|---|---|
| `FBMCPC_INGEST_WRITERS` | int | `4` | ≥ 1 | Concurrent database COPY sessions for ingest. | `Ingest:Writers` |
| `FBMCPC_CPUS` | number | `1.0` | > 0 | CPU limit of the container. | - |
| `FBMCPC_SANDBOX` | bool | `true` | `true`, `false` | The workflow sandbox (daph's `/sandbox`). The image carries fbmcp-w in `/app/fbmcp-w`; it reads the `fbmcp-w`, `fbme`, `fbmp` and `fbmdr` licenses from `/licenses`. | `Sandbox:Enabled` |

### fbmcp-w (the agent)

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `FBMCP_INSTANCE_ID` | string | `docker-agent-01` | 1-128 of `A-Z a-z 0-9 . _ -` | The agent's id. On every row it reports. |
| `FBMCP_WORKFLOWS` | list | the seven `always-on-*` workflows | comma-separated workflow ids | The workflows this agent syncs from fbmcp-c and runs. |
| `FBMCP_AUDIT_KEY` | string, **secret** | a development key | ≥ 32 characters | HMAC key of the audit trail (`audit.hmacKey`). |
| `FBMCP_API_TOKEN` | string, **secret** | empty | - | The agent's token for fbmcp-c: create the agent and a token in the portal (Agents). Empty: the agent stays off. |
| `FBMCP_CPUS` | number | `5.5` | > 0 | CPU limit of the container; the agent sizes its thread pools to it (`FBMCP_CPU_CORES`). |
| `FBMCP_SEGMENT_WINDOW` | int | `16` | 1-256 | Segment requests to fbmcp-c in flight at once. |

The folder `input/` is the agent's inbox (`/data/input`); `licenses/` holds the license files (`/licenses`).

### fbmcp-query and fbmcp-assist

| Setting | Type | Default | Values | Meaning | Sets |
|---|---|---|---|---|---|
| `FBMCP_QUERY_CPUS` | number | `0.5` | > 0 | CPU limit of fbmcp-query. | - |
| `FBMCP_ADMIN_CPUS` | number | `0.25` | > 0 | CPU limit of fbmcp-admin. | - |
| `FBMCP_ASSIST_CPUS` | number | `0.5` | > 0 | CPU limit of fbmcp-assist. | - |
| `LLM_PROVIDER` | enum | `openai` | `openai`, `anthropic` | Which model API AI mode uses. `openai` is any OpenAI-compatible server. | `Llm:Provider` |
| `LLM_BASE_URL` | URL | empty | - | The OpenAI-compatible server (llama.cpp `llama-server` `http://host.docker.internal:8081/v1`, Ollama `…:11434/v1`, LM Studio `…:1234/v1`, vLLM). With `LLM_MODEL`, it switches AI mode on. | `Llm:BaseUrl` |
| `LLM_MODEL` | string | empty | the server's model name | The model. Empty: AI mode stays off (unless an admin sets a model in daph). | `Llm:Model` |
| `LLM_API_KEY` | string, **secret** | empty | - | API key of the model server, if it needs one. | `Llm:ApiKey` |
| `LLM_ALLOWED_HOSTS` | comma-separated host names | `host.docker.internal` | - | The model hosts an admin may choose in daph, besides `api.openai.com`, `api.anthropic.com` and the host of `LLM_BASE_URL`. Any other address is refused, so the assistant (and its API key) cannot be pointed at a service inside the stack. | `Llm:AllowedHosts` |
| `LLM_MAX_OUTPUT_TOKENS` | int | `1024` | ≥ 1 | Longest answer in tokens. | `Llm:MaxOutputTokens` |
| `ANTHROPIC_API_KEY` | string, **secret** | empty | - | Claude API key, with `LLM_PROVIDER=anthropic`. Questions and the data the tools read then go to Anthropic. | - |

AI mode is off until a model is set up. An admin can also choose the model in daph (Settings > AI model), and switch AI mode off there. That choice is kept in the `assist_data` volume and wins over the `LLM_*` settings: after a switch-off, they and `ANTHROPIC_API_KEY` are ignored until an admin switches AI mode on again.

### Branding (daph and the sign-in page)

Files named here go in the folder `brand/`; give the file name without the folder.

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `BRAND_NAME` | string | empty (daph) | - | The product name in the portal and on the sign-in page. |
| `BRAND_LOGO` | file | empty | `.svg`, `.png`, … in `brand/` | Replaces daph's mark. Without `BRAND_NAME`, shown alone. |
| `BRAND_LOGO_DARK` | file | empty | file in `brand/` | The logo for the dark theme. |
| `BRAND_FAVICON` | file | empty | file in `brand/` | The browser tab icon. |
| `BRAND_ACCENT` | color | black | CSS color (`#14532d`) | Highlight color: primary buttons, toggles, progress bars. |
| `BRAND_ACCENT_DARK` | color | `BRAND_ACCENT` | CSS color | Highlight color in the dark theme. |
| `BRAND_FONT_FAMILY` | string | `Outfit` | CSS font family | The interface font. |
| `BRAND_FONT_CSS` | URL | empty | stylesheet URL | A stylesheet that declares the font (for example Google Fonts). |
| `BRAND_FONT_FILE` | file | empty | `.woff2` (best) in `brand/` | Or a font file. |

---

## 2. fbmcp-c

**Where settings go** (later wins): `appsettings.json` (shipped defaults, next to the program) → `appsettings.Local.json` (yours, next to the
program; reloaded on change) → environment variables (`Section__Key`) → command line (`--Section:Key=value`).
As a Windows service, files are read next to `Fbmcp.Api.exe`. Model: `src/Fbmcp.Api.Core/Options.cs`.

### Hosting

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `ASPNETCORE_URLS` (env) | URL list | `http://localhost:5000` (`http://+:5080` in Docker) | `;`-separated URLs | Where the API listens. |
| `Kestrel:Endpoints:<name>:Url` | URL | - | `https://0.0.0.0:5443` | An endpoint, for example HTTPS with `Kestrel:Endpoints:Https:Certificate` (`Subject`, `Store`, `Location`, or `Path`/`Password`). |
| `Portal:Path` | path | empty | folder with daph's built files | Serve the portal from the same origin. Then `Cors:Origins` can stay empty and daph's `apiUrl` empty. |
| `Cors:Origins` | list of URL | `[]` | origins (`https://portal.example`) | Origins allowed to call `/api/v1` (the portal on another origin). The agent API never allows CORS. |
| `Logging:LogLevel:Default` | enum | `Information` | `Trace`, `Debug`, `Information`, `Warning`, `Error`, `Critical`, `None` | Log level. |

### Database

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `ConnectionStrings:Database` | string, **secret** | `Host=localhost;Database=fbmcpc` | Npgsql connection string | PostgreSQL 17 or newer. Required. |
| `Database:MigrateOnStartup` | bool | `false` | `true`, `false` | Apply database migrations at start. `/health/ready` answers 503 while one is missing. |

### Sign-in (Keycloak)

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `Keycloak:Authority` | URL | empty (required) | `https://keycloak.example/realms/fbmcp` | The realm, as it appears in tokens (`iss`). |
| `Keycloak:MetadataAddress` | URL | - | - | Where to read the realm's OIDC metadata, when it differs from the authority (inside Docker). |
| `Keycloak:Audience` | string | `fbmcp-c` | client id | Audience that access tokens must carry. |
| `Keycloak:ClientId` | string | `fbmcp-c` | client id | Client whose client roles (`viewer`, `operator`, `admin`) are read. |
| `Keycloak:RequireHttpsMetadata` | bool | `true` | `true`, `false` | Refuse non-HTTPS metadata. `false` only for local development. |

### Agents and work

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `Agents:ActivityWindowSeconds` | int | `90` | ≥ 1 | Another session of an agent id counts as active this long after its last call. |
| `Work:LeaseSeconds` | int | `60` | ≥ 1 | How long an agent holds a work item before it must renew. |
| `Work:OfferSeconds` | int | `60` | ≥ 1 | How long an offered item is kept for the agent it was offered to. |
| `Work:MaxAttempts` | int | `3` | ≥ 1 | Attempts before a work item fails. |
| `Work:ExpiryCheckSeconds` | int | `10` | ≥ 1 | How often expired leases are looked for. |
| `Work:PollCheckMilliseconds` | int | `1000` | ≥ 1 | How often a long-poll looks for new work. |
| `Configs:MaxSchemaVersion` | int | `4` | ≥ 1 | Highest workflow `schemaVersion` fbmcp-c knows; higher ones get a warning. |
| `Configs:MaxConfigBytes` | int | `1048576` | ≥ 1 | Largest workflow config accepted. |
| `Ingest:Writers` | int | `4` | ≥ 1 | Concurrent COPY sessions; further requests wait. |

### Retention

`0` keeps forever.

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `Retention:RunEventsDays` | int | `90` | ≥ 0 | Days of run events kept. |
| `Retention:RunResultsDays` | int | `0` | ≥ 0 | Days of run results kept. |
| `Retention:AuditDays` | int | `0` | ≥ 0 | Days of audit entries kept. |
| `Retention:ReportRowsDays` | int | `0` | ≥ 0 | Days of report rows kept. |
| `Retention:SummariesDays` | int | `0` | ≥ 0 | Days of summaries kept. |
| `Retention:SnapshotStaleHours` | int | `24` | ≥ 0 | Hours after which a snapshot workflow's run that never committed or aborted has its data deleted. `0` never cleans. |
| `Retention:IntervalHours` | int | `24` | ≥ 1 | How often the maintenance job (partitions, retention) runs. |

### Licenses (fbmcp-c's and daph's)

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `License:Dir` | path | `licenses` | folder | Folder with `fbmcp-c.lic` and `daph.lic`. Relative to the program's folder. |
| `License:FbmcpCPath` | path | - | file | Explicit path of fbmcp-c's license. |
| `License:DaphPath` | path | - | file | Explicit path of daph's license (as fbmcp-c reports it). |
| `License:RefreshSeconds` | int | `60` | ≥ 1 | How often licenses are read and checked again. |
| `FBMCP_C_LICENSE` / `DAPH_LICENSE` (env) | string, **secret** | - | `FBM1.…` token | The license token itself. |
| `FBMCP_C_LICENSE_FILE` / `DAPH_LICENSE_FILE` (env) | path | - | file | A file holding the token. |

Order: a license uploaded in the portal, the `License:*Path` file, the `*_LICENSE` variable, the `*_LICENSE_FILE` variable,
then `License:Dir`. Of the usable ones, the one that runs longest wins.

---

## 3. daph

**Where settings go:** `config.json` next to `index.html`, read once when the portal loads. One build serves every deployment.
In Docker the container writes it at start from environment variables (**Env** column). Model: `src/app/core/config.ts`.

| Setting | Type | Default | Values | Meaning | Env (Docker) |
|---|---|---|---|---|---|
| `apiUrl` | URL | empty | without `/api/v1` | fbmcp-c's base URL. Empty: the portal's own origin (fbmcp-c serves the portal, `Portal:Path`). | `API_URL` |
| `assistUrl` | URL | empty | - | fbmcp-assist's base URL. Empty: no AI mode. | `ASSIST_URL` |
| `auth.authority` | URL | empty | realm URL | Keycloak realm. The portal is a public client (authorization code flow with PKCE). | `KEYCLOAK_AUTHORITY` |
| `auth.clientId` | string | `fbmcp-portal` | client id | Keycloak client of the portal. Its tokens must carry `fbmcp-c` as audience. | `KEYCLOAK_CLIENT_ID` |
| `brand.name` | string | empty | - | Product name. | `BRAND_NAME` |
| `brand.logo` | URL | empty | path or URL | Logo. | `BRAND_LOGO` |
| `brand.logoDark` | URL | empty | path or URL | Logo for the dark theme. | `BRAND_LOGO_DARK` |
| `brand.favicon` | URL | empty | path or URL | Tab icon. | `BRAND_FAVICON` |
| `brand.accent` | color | black | CSS color | Highlight color. | `BRAND_ACCENT` |
| `brand.accentDark` | color | `brand.accent` | CSS color | Highlight color, dark theme. | `BRAND_ACCENT_DARK` |
| `brand.font` | object | - | `{ "family", "css"?, "src"? }` | Interface font: family, plus a stylesheet URL or a font file. | `BRAND_FONT_*` |
| `brand.monoFont` | object | - | `{ "family", "css"?, "src"? }` | Monospace font. | - |

Example: `daph/docs/examples/config.acne-corp.json`. daph's license: `daph.lic` next to `index.html`, or the one fbmcp-c holds.
In the browser, `localStorage` keeps per-user choices such as `daph.theme` (`system`, `light`, `dark`).

---

## 4. fbmcp-w

**Where settings go:**

- The **instance config** `fbmcp.json` (one per machine; `--config <file>`, else `$FBMCP_CONFIG`, else `./fbmcp.json`).
- One **workflow config** per workflow, `<workflowsDir>/<id>.json` (synced from fbmcp-c in remote mode).
- Both are JSON with comments and trailing commas. Unknown keys are errors. JSON Schemas: `schema/` in the package, or `fbmcp config schema instance|workflow`.
- Layers, later wins: built-in defaults → the local file → the remote workflow config from fbmcp-c → environment variables → `--set path=value`.
  Environment form: `FBMCP__RUNTIME__MAXCONCURRENTRUNS=2` (instance), `FBMCP__WORKFLOWS__DRIVER_LOGS__EXTRACT__KIND=cab` (workflow; upper case, `-` as `_`).
- Any string may hold `${env:NAME}` or `${env:NAME:-default}`; it is resolved only when running, never logged or hashed.
- `fbmcp config show --sources` prints the effective config and which layer set each value.

### Instance config (`fbmcp.json`)

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `schemaVersion` | int | `1` | `1` | Format version. |
| `instanceId` | string | - (required) | 1-128 of `A-Z a-z 0-9 . _ -` | Unique id; on every row; the agent id towards fbmcp-c. |
| `runtime.maxConcurrentRuns` | int | `4` | ≥ 1 | Runs at the same time. |
| `runtime.workDir` | path | `./work` | folder | Temporary files of runs. |
| `runtime.allowedInputRoots` | list of path | `[]` | folders | Archives must be under one of these. Empty: no limit. Required in remote mode. |
| `native.fbme` / `native.fbmp` / `native.fbmdr` | path | - | file | A specific native library. Default: the copies next to the program. |
| `native.checkVersions` | bool | `true` | `true`, `false` | Refuse libraries that report other versions than fbmcp-w was built with. |
| `workflowsDir` | path | `./workflows` | folder | Folder of the workflow files. |
| `audit.dir` | path | `./audit` | folder | Where the audit trail is written. |
| `audit.hmacKey` | string, **secret** | - | use `${env:NAME}` | HMAC-SHA-256 key of the audit entries. |
| `audit.allowUnsigned` | bool | `false` | `true`, `false` | Run without an HMAC key. Development only. |
| `remote.enabled` | bool | `false` | `true`, `false` | Connect to fbmcp-c (work, config sync, ingest). |
| `remote.baseUrl` | URL | - | `https://…` | fbmcp-c's base URL. Plain HTTP only to loopback. |
| `remote.auth.type` | enum | `bearer` | `bearer`, `apiKey` | How the agent authenticates. |
| `remote.auth.token` | string, **secret** | - | use `${env:FBMCP_API_TOKEN}` | The token or API key. |
| `remote.auth.headerName` | string | `X-Api-Key` | header name | Header of the API key (`apiKey`). |
| `remote.sync.intervalSec` | int | `300` | ≥ 1 | Seconds between config syncs. |
| `remote.workflows` | list of string | `[]` | workflow ids | Workflows this instance syncs and runs. |
| `backup.dir` | path | `./backup` | folder | Analyzed archives go to `<dir>/<yyyy-MM-dd>/<cycleId>/`, failed ones to `<dir>/failed/…`. |
| `backup.mode` | enum | `copy` | `copy`, `move` | `move` deletes the archive after the copy is checked. |
| `cycle.inputDir` | path | - | folder | Inbox of scheduled cycles. Null: only archives passed in. |
| `cycle.patterns` | list of string | `["*.cab", "*.zip"]` | `*` and `?` globs, case ignored | Archive names to take from `inputDir`. |
| `cycle.recursive` | bool | `false` | `true`, `false` | Include sub-folders of `inputDir`. |
| `cycle.settleSec` | int | `30` | ≥ 0 | Skip files changed less than this many seconds ago. |
| `cycle.intervalSec` | int | `0` | ≥ 0 | `fbmcp serve` starts a cycle this often. `0`: never. |
| `license.dir` | path | `./licenses` | folder | Folder with `fbmcp-w.lic`, `fbme.lic`, `fbmp.lic`, `fbmdr.lic`. |
| `license.path` | path | - | file | fbmcp-w's license file. Wins over `dir` and the environment. |
| `license.fbmePath` | path | - | file | fbme's license file. |
| `license.fbmpPath` | path | - | file | fbmp's license file. |
| `license.fbmdrPath` | path | - | file | fbmdr's license file. |

### Environment variables

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `FBMCP_CONFIG` | path | `./fbmcp.json` | file | The instance config, when `--config` is not given. |
| `FBMCP_CPU_CORES` | number | all cores | > 0 (`4.5`) | Cores the agent may keep busy (the container's CPU quota). |
| `FBMCP_SEGMENT_WINDOW` | int | `16` | 1-256 | Segment requests in flight across the process. |
| `FBMCP_SEGMENTS` | enum | on | `0` | `0` keeps every reporter on fbmdr instead of fbmcp-c's segment ingest. |
| `FBMCP_W_LICENSE` / `FBMCP_W_LICENSE_FILE` | string / path | - | token / file | fbmcp-w's license. |
| `FBME_LICENSE` / `FBME_LICENSE_FILE`, `FBMP_LICENSE` / `FBMP_LICENSE_FILE`, `FBMDR_LICENSE` / `FBMDR_LICENSE_FILE` | string / path | - | token / file | The libraries' licenses ([12](#12-licenses-at-a-glance)). |
| `FBME_LIBRARY` / `FBMP_LIBRARY` / `FBMDR_LIBRARY` | path | - | file | Load this native library instead of the packaged one. |

The Docker image adds `FBMCP_INSTANCE_ID`, `FBMCP_WORKFLOWS`, `FBMCP_AUDIT_KEY`, `FBMCP_API_TOKEN` and `FBMCP_API_URL`, from which it writes `fbmcp.json` ([1](#fbmcp-w-the-agent)). The workflow policy lists in `runtime`
(`allowedPlugins`, `allowedEnv`, `allowedOutputRoots`, `allowedReportHosts`) are empty in `fbmcp-w/fbmcp.template.json`:
pulled workflows may write only under `/data/work` and send only to fbmcp-c.

### Workflow config (`workflows/<id>.json`)

The file name must equal `id`. A key left out behaves as the library does without it.

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `schemaVersion` | int | `1` | `1`, `2` | `2` adds `categories`. |
| `id` | string | - (required) | the file name | Workflow id. |
| `revision` | int | set by fbmcp-w | - | Not part of the hash; the history is authoritative. |
| `description` | string | - | - | Free text. |
| `extract.kind` | enum | - | `zip`, `cab`, `zipWithCab`, `cabWithZip`, `cabWithCab` | Archive kind (outer, with inner for nested ones). |
| `extract.format` / `extract.innerFormat` | string | - | `zip`, `cab` | Instead of `kind`: the input and inner format names. |
| `extract.folder` | string | root | path in the archive | Folder to look in. |
| `extract.match.extensions` | list | - | `.log`, … | File extensions to take. |
| `extract.match.globs` / `extract.match.pathGlobs` | list | - | globs | On the file name / on the path below `folder`. |
| `extract.match.recursive` | bool | - | - | Include sub-folders. |
| `extract.match.caseSensitive` | bool | - | - | Case-sensitive matching. |
| `extract.nested.innerDetect` | enum | - | `extension`, `magic` | How inner archives are recognized. |
| `extract.nested.innerFolder` | string | anywhere | path | Where inner archives are. |
| `extract.nested.innerZipMode` | enum | - | `stream`, `materialize` | How inner ZIPs are read. |
| `extract.strategy` | enum | `auto` | `auto`, `locations`, `callback`, `folder` | How files reach the parser. |
| `extract.callback.serial` / `.chunked` / `.chunkSizeKb` / `.skipCrcCheck` | bool / bool / int / bool | - / `true` / `1024` / `false` | - | Callback strategy: one thread, chunked hand-over, chunk size, skip CRC checks. |
| `extract.folderOutput.layout` | enum | - | `perArchive`, `relativeToFolder`, `flat` | Folder strategy layout. |
| `extract.folderOutput.overwrite` | enum | - | `replace`, `skip`, `error`, `rename` | Name clashes. |
| `extract.folderOutput.skipTimestamps` / `.skipAttributes` / `.durable` | bool | - | - | Folder strategy file handling. |
| `extract.ioMode` | enum | `auto` | `auto`, `read`, `map` | Read or memory-map archives. |
| `extract.context.threads` / `.maxOpenArchives` / `.maxActiveArchives` / `.maxInnerArchives` | int | library default | ≥ 0 | fbme concurrency limits. |
| `extract.context.memoryBudgetMb` / `.memoryBudgetPercent` / `.maxMemoryBudgetMb` | int | `0` / `75` / 16 GB | - | fbme memory budget (`0` MB: percent of RAM, capped). |
| `extract.context.maxCpuPercent` | int | `0` (no limit) | 0-100 | fbme CPU cap. |
| `extract.hints.archiveCount` / `.totalBytes` / `.expectedEntries` | int | - | - | Sizing hints. |
| `parse.parser` | string | - (required) | `lines`, `pattern`, `jsonl`, `syslog`, `logfmt`, `csv`, or a plugin's parser | fbmp parser. |
| `parse.settings` | object | `{}` | strings, numbers, booleans, lists | Parser settings (lists are joined with commas). Unknown settings of built-in parsers are warnings. |
| `parse.options.copyStrings` / `.lineNumbers` / `.multiline` / `.keepMalformed` / `.assumeSorted` | bool | - | - | fbmp record options. |
| `parse.options.defaultYear` | int | current year | - | Year for timestamps without one. |
| `parse.options.maxRecords` | int | `0` (no limit) | ≥ 0 | Stop after this many records. |
| `parse.options.encoding` | enum | `auto` | `auto`, `utf8`, `utf16le`, `utf16be` | Input encoding. |
| `parse.context.threads` / `.memoryBudgetMb` / `.memoryBudgetPercent` / `.maxMemoryBudgetMb` / `.maxCpuPercent` | int | performance cores / `0` / `75` / 16 GB / `100` | - | fbmp concurrency and memory. |
| `parse.filter` | object | keep all | one operator per node: `all`, `none`, `timeRange {from,to}`, `contains`, `equals`, `prefix`, `exists`, `regex` (PCRE2), `and`, `or`, `not`; text operators take `attribute` and `caseInsensitive` | Which records to keep. |
| `parse.plugins` | list of path | `[]` | files or folders | fbmp parser plugins, relative to the workflow file. |
| `report` | object | - | fbmdr's config ([7](#7-fbmdr)) plus `attributes` | fbmcp-w sets `input`. `attributes`: the parsed attributes to report, one text column each. |
| `bridge.duplicateAttributes` | enum | - | `first`, `last`, `array` | When a record has an attribute twice. |
| `terminal.source` | enum | `none` | `none`, `machineName`, `archiveName`, `archiveFile` | How each archive's terminal is found. |
| `terminal.pattern` | regex | - | group `terminal` or group 1 | For `archiveName` / `archiveFile`. |
| `terminal.file` | glob | - | with `/`: path glob; without: name glob | For `archiveFile`: the file inside the archive. |
| `terminal.archive` / `terminal.kind` | object / enum | - / `extract.kind` | kinds as `extract.kind`, or `None` | The archive that holds that file, when not the log archive. |
| `terminal.encoding` | enum | `auto` | `auto`, `utf8`, `utf16le`, `utf16be`, `latin1` | Encoding of that file. |
| `terminal.maxFileKb` | int | - | ≥ 1 | Larger files count as missing. |
| `terminal.onMissing` | object | - | see the schema | What happens when no terminal is found. |
| `summary.groupBy` | list | `["terminal", "day"]` | `terminal`, `archive`, `file`, `day`, `attrs.<key>` | Summary groups. |
| `summary.reporters` | list | `[]` | fbmdr reporters | Where summary rows go. Empty: only in the run result. |
| `categories.entries` | list | `[]` | see the schema | Derived findings counted per UTC day (`schemaVersion` 2). |
| `categories.reporters` | list | `[]` | fbmdr reporters | Where category rows go. |
| `audit.hashFiles` | bool | `false` | `true`, `false` | Also hash files read in place (reads them twice). |

### Command line (`fbmcp`)

`version`, `run -w <id> -a <archive>… [--set k=v] [--json]`, `cycle [-a <archive>…]`, `validate [-w <id>] [--no-native]`,
`config show|schema|sync|pull|push|diff`, `workflow list|history|snapshot`, `audit verify|export|ship`, `serve`,
`license status|verify`. Every command takes `--config <file>`. Exit codes: `0` ok, `1` failed, `2` invalid config,
`3` partly succeeded, `4` license not usable, `130` cancelled. Details: `fbmcp-w/docs/features/cli.md`.

---

## 5. fbme

**Where settings go:** fbme is a library. Its settings are `ContextOptions` and the request options of its C++ and C APIs
(`include/fbme/`, `docs/features/c-api.md`). Inside fbmcp they come from a workflow's `extract` section ([4](#workflow-config-workflowsidjson)),
which maps one to one onto them. The only process-wide settings are the license:

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `license_text` (API) | string, **secret** | - | `FBM1.…` | The token. Wins over everything below. |
| `license_path` (API) | path | - | file | A file holding the token. |
| `FBME_LICENSE` (env) | string, **secret** | - | `FBM1.…` | The token. |
| `FBME_LICENSE_FILE` (env) | path | - | file | A file holding the token. |
| `fbme.lic` | file | - | - | Looked for in: the current folder, the library's folder, the executable's folder (macOS), `/etc/fbm/fbme.lic` (macOS, Linux), `%ProgramData%\fbm\fbme.lic` (Windows). |

Supported formats: ZIP and CAB, also nested in each other. Details: `fbme/docs/features/`.

---

## 6. fbmp

**Where settings go:** fbmp is a library. Its settings are the session, parser and filter options of its C++ and C APIs
(`include/fbmp/`, `docs/features/c-api.md`). Inside fbmcp they come from a workflow's `parse` section ([4](#workflow-config-workflowsidjson)).

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| Parser | string | - | `lines`, `pattern`, `jsonl`, `syslog`, `logfmt`, `csv`, or a plugin | `fbmp/docs/features/parsers.md` lists each parser's settings. |
| Filter | tree | keep all | see `parse.filter` | `fbmp/docs/features/filters.md`. |
| Plugins | path | - | `.so`, `.dylib`, `.dll` | Parser plugins (`fbmp/docs/features/custom-parsers.md`). |
| `FBMP_LICENSE` / `FBMP_LICENSE_FILE` (env), `fbmp.lic` | as fbme | - | - | The license, looked up like fbme's, with `fbmp` in place of `fbme`. |

---

## 7. fbmdr

**Where settings go:** one JSON report config, passed to the C/C++ API or to `fbmdr-cli -c <file>`. Inside fbmcp it is a workflow's
`report` section (fbmcp-w sets `input`) and the `reporters` of `summary` and `categories`. Details: `fbmdr/docs/features/`.

### `runtime`

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `runtime.threads` | int | all cores | ≥ 1 | Parser threads. |
| `runtime.batch_rows` | int | `65536` | 1-16777216 | Most rows in one batch. |
| `runtime.chunk_kb` | int | `16384` | ≥ 4 | Input bytes per parse task. |
| `runtime.memory_budget_mb` | int | `256` | ≥ 8 | Bound for data in flight. |
| `runtime.preserve_order` | bool | `true` | `true`, `false` | Reporters get rows in input order. |
| `runtime.on_row_error` | enum | `skip` | `skip`, `null`, `fail` | What a bad record does. |
| `runtime.max_error_logs` | int | `10` | ≥ 0 | Skipped records that are logged. |
| `runtime.plugin_dirs` | list of path | `[]` | folders | Load every reporter plugin in these folders. |
| `FBMDR_PLUGIN_PATH` (env) | path list | - | folders, separated by `:` (`;` on Windows) | Load every reporter plugin in these folders too. |

### `input` and fields

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `input.format` | enum | `auto` | `auto`, `json`, `ndjson` (`jsonl`, `jsonlines`) | Input format. |
| `input.records` | string | `auto` | `auto`, `$`, `$.path[*]` | Where the records are. |
| `input.fields[]` | list | - (required) | objects below | The columns, in order. |
| `fields[].name` | string | - (required) | unique | Column name. |
| `fields[].type` | enum | `string` | `bool`, `int32`, `int64`, `float32`, `float64`, `timestamp`, `string`, `json` (and aliases) | Column type. |
| `fields[].path` | string | `$.<name>` | `$`, `.key`, `['key']`, `[3]` | Where the value is. |
| `fields[].default` | any | - | - | Value when missing or `null`. |
| `fields[].required` | bool | `false` | - | A missing value is a row error. |
| `fields[].format` | enum | `auto` | `auto`, `iso8601`, `epoch_s`, `epoch_ms`, `epoch_us`, `epoch_ns` | Timestamps only. |

### Reporters (`reporters[]`, each with `type`)

| Reporter | Settings (default) |
|---|---|
| `csv` | `path` (required; `-` is stdout), `delimiter` (`,`; `tab`), `quote` (`"`), `header` (true), `null` (`""`), `newline` (`lf`, `crlf`), `quote_all` (false), `bool_as_int` (false), `append` (false) |
| `json` | `path` (required), `layout` (`ndjson`, `array`) |
| `xlsx` | `path` (required), `sheet` (`Report`), `header` (true), `freeze_header` (true), `compression` (1-9, 1), `max_rows_per_sheet` (1048576) |
| `sqlite` | `path` (required), `table` (`report`), `mode` (`append`, `replace`, `truncate`), `create` (true), `timestamp` (`text`, `integer`), `rows_per_statement` (≤ 500), `pragmas` (object) |
| `duckdb` | `path` (required), `table` (`report`), `mode` (`append`, `replace`, `truncate`), `create` (true). Only in builds with `FBMDR_DUCKDB`. |
| `http` | `url` (required, `{{field}}` templates), `method` (`POST`), `headers`, `query`, `auth` (`bearer`, `basic`, `api_key`), `body.mode` (`batch`, `per_row`), `body.format` (`json_array`, `ndjson`, `csv`, `template`, `none`, `json`, `form`), `body.template`, `body.wrap_rows_as`, `body.csv_header` (true), `batch.max_rows` (5000), `batch.max_bytes` (16 MiB), `compression` (`none`, `gzip`), `compression_level` (1), `concurrency` (4), `rate_limit.requests_per_sec`, `retry.max` (3), `retry.backoff_ms` (200), `retry.max_backoff_ms` (30000), `retry.on_status` (408, 429, 500, 502, 503, 504), `success_status` (2xx), `timeout_ms` (60000), `on_failure` (`fail`, `skip`, `dead_letter`), `dead_letter_path`, `verify_tls` (true), `ca_file`, `proxy`, `http2` (true) |
| `null` | none: discards rows (benchmarks, tests) |

`fbmdr-cli` options: `-c, --config FILE` (required), `-i, --input FILE`, `--stdin`, `-p, --plugin FILE` (repeatable),
`--list-reporters`, `-v`/`-vv`, `-q`, `--json-stats`, `--version`.

---

## 8. fbmcp-query

**Where settings go:** as fbmcp-c (`appsettings.json`, environment `Section__Key`, command line). Model: `src/Fbmcp.Query/QueryOptions.cs`.

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `Urls` | URL list | `http://localhost:5000` (`http://+:5090` in Docker) | `;`-separated | Where it listens. |
| `FbmcpC:BaseUrl` | URL | `http://localhost:5080` | - | fbmcp-c, whose operator API answers every tool call. |
| `FbmcpC:Timeout` | duration | `00:00:30` | `hh:mm:ss` | Per call to fbmcp-c. |
| `Keycloak:Authority` | URL | `http://localhost:8080/realms/fbmcp` | realm URL | The realm as it appears in tokens. |
| `Keycloak:MetadataAddress` | URL | - | - | OIDC metadata, when it differs from the authority. |
| `Keycloak:RequireHttpsMetadata` | bool | `true` | - | `false` only for local development. |
| `Keycloak:ClientId` | string | `fbmcp-mcp` | client id | This server's client. Incoming tokens must carry it as audience. |
| `Keycloak:ClientSecret` | string, **secret** | empty | - | Used for token exchange (RFC 8693) to call fbmcp-c as the signed-in user. |
| `Keycloak:TokenEndpoint` | URL | `{Authority}/protocol/openid-connect/token` | - | Token endpoint for the exchange. |
| `Keycloak:TargetAudience` | string | `fbmcp-c` | client id | Audience of the exchanged token. |
| `Mcp:PublicUrl` | URL | `http://localhost:5090/mcp` | - | The MCP endpoint as clients reach it (OAuth metadata). |
| `Mcp:PortalUrl` | URL | - | - | daph's address, for links in answers. |

### fbmcp-admin

The MCP server that configures the portal (`fbmcp-ai/mcp/fbmcp-admin`). Settings as fbmcp-query; model:
`src/Fbmcp.Admin/AdminOptions.cs`.

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `Urls` | URL list | `http://localhost:5000` (`http://+:5110` in Docker) | `;`-separated | Where it listens. |
| `FbmcpC:BaseUrl` / `:Timeout` | URL / duration | `http://localhost:5080` / `00:00:30` | - | fbmcp-c: workflows, agents, credentials, licenses. |
| `Assist:BaseUrl` | URL | `http://localhost:5100` | empty: no AI mode tools | fbmcp-assist: AI mode on or off, and its model. |
| `Assist:Audience` / `:Timeout` | string / duration | `fbmcp-assist` / `00:01:30` | - | fbmcp-assist's client id; per call (trying a model waits up to a minute). |
| `Keycloak:Authority` / `:MetadataAddress` / `:RequireHttpsMetadata` / `:TokenEndpoint` | as fbmcp-query | | | |
| `Keycloak:ClientId` | string | `fbmcp-admin` | client id | This server's client. Incoming tokens must carry it as audience. |
| `Keycloak:ClientSecret` | string, **secret** | empty | - | For the token exchange that calls fbmcp-c and fbmcp-assist as the signed-in user. |
| `Keycloak:FbmcpCAudience` | string | `fbmcp-c` | client id | fbmcp-c's client id, the first audience of the exchanged token. |
| `Mcp:PublicUrl` | URL | `http://localhost:5110/mcp` | - | The MCP endpoint as clients reach it (OAuth metadata). |

---

## 9. fbmcp-assist

**Where settings go:** as fbmcp-c. Model: `src/Fbmcp.Assist/AssistOptions.cs`. The model settings an admin saves in daph
(Settings > AI model) are kept in `Llm:SettingsFile` and win over the `Llm:*` settings below.

| Setting | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `Urls` | URL list | `http://localhost:5000` (`http://+:5100` in Docker) | `;`-separated | Where it listens. |
| `Cors:Origins` | list of URL | `["http://localhost:4200"]` | origins | daph's origins. |
| `FbmcpC:BaseUrl` | URL | `http://localhost:5080` | - | fbmcp-c, to check proposed tiles. |
| `FbmcpC:Timeout` | duration | `00:00:30` | `hh:mm:ss` | Per call. |
| `Query:McpUrl` | URL | `http://localhost:5090/mcp` | - | fbmcp-query's MCP endpoint. |
| `Query:Audience` | string | `fbmcp-mcp` | client id | The audience fbmcp-query accepts. |
| `Query:Tools` | list | `[]` (all) | tool names | The fbmcp-query tools the model may use. Leave out the row tools for small local models. |
| `Keycloak:Authority` / `:MetadataAddress` / `:RequireHttpsMetadata` / `:TokenEndpoint` | as fbmcp-query | | | |
| `Keycloak:ClientId` | string | `fbmcp-assist` | client id | This service's client; daph's tokens must carry it as audience. |
| `Keycloak:ClientSecret` | string, **secret** | empty | - | Used only for token exchange. |
| `Keycloak:FbmcpCAudience` | string | `fbmcp-c` | client id | Audience of tokens for fbmcp-c. |
| `Keycloak:RolesClient` | string | `fbmcp-c` | client id | Client whose roles daph's token carries. |
| `Keycloak:AdminRole` | string | `admin` | role | Role that may change the model in daph. |
| `Llm:Provider` | enum | `openai` | `openai`, `anthropic` | Model API. |
| `Llm:BaseUrl` | URL | - (OpenAI's own API) | `http://localhost:8081/v1` | OpenAI-compatible server. |
| `Llm:Model` | string | empty (`claude-opus-5-5` for anthropic) | - | Model name. |
| `Llm:ApiKey` | string, **secret** | empty (anthropic: `ANTHROPIC_API_KEY`) | - | Model API key. |
| `Llm:Cloud` | bool | `true` for anthropic and OpenAI's own API, else `false` | - | Whether questions leave the installation. daph shows it to the user. |
| `Llm:MaxToolRounds` | int | `6` | ≥ 1 | Most model calls with tool calls in one answer. |
| `Llm:MaxOutputTokens` | int | `4096` | ≥ 1 | Most tokens in one answer. |
| `Llm:Timeout` | duration | `00:03:00` | `hh:mm:ss` | One answer, all rounds included. |
| `Llm:SettingsFile` | path | `data/model-settings.json` | file | Where daph's model settings are kept. Holds the API key: readable by this service only. |

---

## 10. Local MCP servers (fbme-mcp, fbmp-mcp, fbmdr-mcp, fbmcp-w-mcp)

**Where settings go:** command-line options and environment variables, set in the MCP client's server entry
(`command`, `args`, `env`). They run over stdio; there is no port. Install guides for agents: `fbmcp-ai/mcp/<server>/docs/agent-install.md`.

| Setting | Servers | Type | Default | Meaning |
|---|---|---|---|---|
| `--root <folder>` | all | path, repeatable | the current folder | Folders the tools may read. Relative paths in tool calls start at the first. |
| `--output <folder>` | fbme-mcp, fbmdr-mcp, fbmcp-w-mcp | path | - (writing is off) | The only folder the server may write to. |
| `--plugin <file\|folder>` | fbmp-mcp | path, repeatable | - | fbmp parser plugins to load. |
| `--workflows <folder>` | fbmcp-w-mcp | path | - | An fbmcp-w workflows folder to list and check workflows from. Never written. |
| `--license-dir <folder>` | fbmcp-w-mcp | path | fbmcp-w's own search | Folder with `fbmcp-w.lic`, `fbme.lic`, `fbmp.lic`, `fbmdr.lic`. |
| `--license-file <file>` | fbme-mcp, fbmp-mcp, fbmdr-mcp | path | the library's own search | The library's license file. |
| `--instance-id <id>` | fbmcp-w-mcp | string | `fbmcp-w-mcp` | The `instance` column of every row. |
| `--allow-http` | fbmdr-mcp, fbmcp-w-mcp | flag | off | Allow the `http` reporter. |
| `--allow-env` | fbmdr-mcp, fbmcp-w-mcp | flag | off | Allow `${env:NAME}` in configs. |
| `--fbme-library` / `--fbmp-library` / `--fbmdr-library <path>` | fbme-mcp / fbmp-mcp / fbmdr-mcp | path | the copy next to the server | Use another native library. |
| `--check` | all | flag | - | Print versions, license state and folders, run a small test, exit (0 = works). |
| `--version` | all | flag | - | Print versions and exit. |
| `FBME_LICENSE(_FILE)`, `FBMP_LICENSE(_FILE)`, `FBMDR_LICENSE(_FILE)` (env) | fbme-mcp, fbmp-mcp, fbmdr-mcp | token / path | - | The library's license ([12](#12-licenses-at-a-glance)). |

---

## 11. fbmcp-l

**Where settings go:** command-line options of `fbmcp-l` (the license tool). It works on a folder that holds one sub-folder per
product (`daph`, `fbmcp-c`, `fbmcp-w`, `fbme`, `fbmp`), given with `--root` (default: the current folder). The release package is such a folder.

| Command | Options | Meaning |
|---|---|---|
| `keygen <module>` | `--kid <kid>` (required), `--root` | New Ed25519 key pair; the private key goes to `<module>/keys/private/` (never commit or ship it). |
| `issue <module>` | `--kid`, `--customer`, `--expires yyyy-mm-dd` (required); `--nbf`, `--warn-days` (30), `--grace-days` (14), `--max-major` (current major), `--out`, `--root` | Issues a license file into `<module>/issued/`. |
| `verify <module> <file>` | `--test-keys`, `--major`, `--now`, `--root` | Verifies a license as the product would. |
| `inspect <file>` | - | Prints the payload without verifying it. |
| `export-pubkeys <module>\|--all` | `--test-keys`, `--root` | Writes the public key tables the products compile in. |
| `gen-vectors <module>\|--all` | `--root` | Writes the golden test vectors. |

### The license token (`FBM1.<payload>.<signature>`)

| Field | Type | Default | Values | Meaning |
|---|---|---|---|---|
| `v` | int | - | `1` | Format version. |
| `kid` | string | - | a key id of the product | Which public key verifies it. |
| `jti` | string | - | unique | License id (revocation, audit). |
| `product` | enum | - | `fbmp`, `fbme`, `fbmcp-w`, `fbmcp-c`, `daph` | The product it is for. |
| `customer` | string | - | - | Licensee name. |
| `iat` / `nbf` / `exp` | int | - | Unix seconds; `exp` `0` = perpetual | Issued, valid from, expires. |
| `warn_days` | int | `30` | ≥ 0 | Warning window before `exp`. |
| `grace_days` | int | `14` | ≥ 0 | Days after `exp` it still works, with a warning. |
| `max_major` | int | - | ≥ 0 | Highest major version of the product it allows. |

---

## 12. Licenses at a glance

Each product needs its own license file. The first source found wins, except fbmcp-c, which takes the usable one that runs longest.

| Product | File | Token / file variables | Config settings | Also looks in |
|---|---|---|---|---|
| fbmcp-c | `fbmcp-c.lic` | `FBMCP_C_LICENSE`, `FBMCP_C_LICENSE_FILE` | `License:FbmcpCPath`, `License:Dir` | an upload in the portal |
| daph | `daph.lic` | `DAPH_LICENSE`, `DAPH_LICENSE_FILE` (in fbmcp-c) | `License:DaphPath`, `License:Dir` (fbmcp-c) | `daph.lic` next to the portal's `index.html`; an upload in the portal |
| fbmcp-w | `fbmcp-w.lic` | `FBMCP_W_LICENSE`, `FBMCP_W_LICENSE_FILE` | `license.path`, `license.dir` | - |
| fbme | `fbme.lic` | `FBME_LICENSE`, `FBME_LICENSE_FILE` | `license.fbmePath`, `license.dir` (fbmcp-w); `license_text`, `license_path` (API) | current folder, library folder, `/etc/fbm/`, `%ProgramData%\fbm\` |
| fbmp | `fbmp.lic` | `FBMP_LICENSE`, `FBMP_LICENSE_FILE` | `license.fbmpPath`, `license.dir` (fbmcp-w); API options | as fbme |
| fbmdr | `fbmdr.lic` | `FBMDR_LICENSE`, `FBMDR_LICENSE_FILE` | `license.fbmdrPath`, `license.dir` (fbmcp-w); `fbmdr_ctx_set_license` (API); `--license` (`fbmdr-cli`); `--license-file` (fbmdr-mcp) | as fbme |

In Docker, all six files go in `licenses/` (mounted at `/licenses`).

---

## 13. Build options

Only for building from source. Release packages and images use the values in **Release**.

| Setting | Component | Type | Default | Release | Meaning |
|---|---|---|---|---|---|
| `FBME_BUILD_TESTS`, `FBMP_BUILD_TESTS` | fbme, fbmp | bool | `ON` when top-level | `OFF` | Build the tests. |
| `FBME_BUILD_BENCH`, `FBMP_BUILD_BENCH` | fbme, fbmp | bool | `ON` when top-level | `OFF` | Build the benchmarks. |
| `FBME_BUILD_SHARED`, `FBMP_BUILD_SHARED` | fbme, fbmp | bool | `ON` | `ON` | Also build the shared library. |
| `FBME_LTO`, `FBMP_LTO` | fbme, fbmp | bool | `ON` | `OFF` | Link-time optimization (off so the static library links with any compiler version). |
| `FBME_BUILD_FUZZERS`, `FBMP_BUILD_FUZZERS` | fbme, fbmp | bool | `OFF` | `OFF` | libFuzzer targets (clang). |
| `FBME_BUILD_EPOCH`, `FBMP_BUILD_EPOCH`, `FBMDR_BUILD_EPOCH` | fbme, fbmp, fbmdr | int | build time | build time | Floor for the license clock-skew check. |
| `FBMP_WITH_PCRE2` | fbmp | enum | `AUTO` | `ON` | Regex filters with PCRE2 (`AUTO`, `ON`, `OFF`). |
| `FBMP_PCRE2_STATIC`, `FBMP_PCRE2_INCLUDE`, `FBMP_PCRE2_LIBRARY` | fbmp | bool, path, path | `OFF`, -, - | static PCRE2 | Link PCRE2 statically from these paths. |
| `FBMP_EXTRA_PARSERS` | fbmp | list | empty | empty | Folders of parsers to compile in (each with `parser.cmake`). |
| `FBMDR_NATIVE` | fbmdr | bool | `ON` | `OFF` | Tune for the build machine's CPU (`-march=native`). |
| `FBMDR_CURL` | fbmdr | bool | `ON` | `ON` | HTTP reporter (libcurl). |
| `FBMDR_DUCKDB`, `FBMDR_DUCKDB_DIR` | fbmdr | bool, path | `OFF`, - | `OFF` | DuckDB reporter. |
| `FBMDR_SANITIZE`, `FBMDR_TSAN` | fbmdr | bool | `OFF` | `OFF` | Sanitizer builds. |
| `FBMDR_BUILD_TESTS`, `FBMDR_BUILD_BENCH`, `FBMDR_BUILD_TOOLS` | fbmdr | bool | `ON` | tests `ON`, bench `OFF`, tools `ON` | Tests, benchmarks, `fbmdr-cli` and `gen-data`. |
| `FbmcpAot` (MSBuild) | fbmcp-w | bool | `false` | `true` | NativeAOT build of `fbmcp`. |
| `FBMCP_SRC` (env) | fbmcp-w, fbmcp-ai | path | the parent folder | - | Where the sibling repositories are. |
