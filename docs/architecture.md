<!-- Copyright (c) 2026 Ioannis Brant-Ioannidis -->
<!-- SPDX-License-Identifier: MIT -->

# fbmcp-docker architecture

fbmcp-docker is the installation of the fbmcp server side. It has no application code of its own. It holds:

- `docker-compose.yml`: eight services, two one-shot Keycloak jobs, the optional reverse proxy (profile `proxy`), their settings, ports,
  volumes and start order.
- One folder per image with its `Dockerfile` (and an `entrypoint.sh` where start-up needs work).
- `keycloak/`: the `fbmcp` realm, daph's sign-in theme, and the scripts of `keycloak-db` (`init-db.sql`) and
  `keycloak-sync` (`sync-realm.sh`).
- `proxy/Caddyfile`: the reverse proxy's sites, one per public URL.
- `licenses/`, `brand/`, `input/`: files mounted into the containers.
- `components.json`: the release version and the tag of every repository it is built from.
- `.github/workflows/`: CI builds every image and a release bundle; release pushes the images.

The whole system is described in daph's [system architecture](../../daph/docs/system.md). Settings:
[CONFIGURATION.md](../CONFIGURATION.md). Installing from a release: [INSTALL.md](../INSTALL.md).

## Services

```mermaid
flowchart TB
  subgraph host["Docker host"]
    pg["postgres :5432<br/>postgres:17, tuned for bulk ingest<br/>volume pgdata"]
    kdb["keycloak-db (one-shot)<br/>creates database keycloak"]
    kc["keycloak :8080<br/>keycloak 26.4, start (production),<br/>realm import, daph sign-in theme"]
    ks["keycloak-sync (one-shot)<br/>DAPH_URL, client secrets → realm"]
    c["fbmcp-c :5080<br/>+ fbmcp-w binary for the sandbox"]
    d["daph :4200 → nginx :80<br/>config.json written at start"]
    q["fbmcp-query :5090"]
    a["fbmcp-admin :5110"]
    as["fbmcp-assist :5100<br/>volume assist_data"]
    w["fbmcp-w (demo agent)<br/>network_mode: service:fbmcp-c<br/>volumes agent_data, input"]
    px["proxy :80 :443 (profile proxy)<br/>caddy 2.10, HTTPS per *_URL<br/>volumes caddy_data, caddy_config"]
  end
  browser(["Browser"])
  mcp(["MCP clients"])
  llm(["Model server<br/>host.docker.internal or cloud"])

  c -- "healthy first" --> pg
  kdb -- "healthy first" --> pg
  kc -- "after keycloak-db,<br/>data in database keycloak" --> pg
  ks -- "after keycloak healthy,<br/>kcadm" --> kc
  c -- "healthy first" --> kc
  d -- "after fbmcp-c healthy" --> c
  q -- "after fbmcp-c healthy" --> c
  a -- "after fbmcp-c healthy" --> c
  as -- "after fbmcp-query healthy" --> q
  w -- "after fbmcp-c healthy,<br/>http://127.0.0.1:5080 (loopback)" --> c
  a --> as
  as --> c
  browser --> d
  browser --> c
  browser --> kc
  browser --> as
  mcp --> q
  mcp --> a
  px -.-> d & c & kc & q & a & as
  as --> llm
```

| Service | Image built from | Port | Mounts | Waits for |
|---|---|---|---|---|
| `postgres` | `postgres:17` | 5432 | `pgdata` | — |
| `keycloak-db` | `postgres:17` (one-shot `psql`) | — | `keycloak/init-db.sql` | postgres |
| `keycloak` | `quay.io/keycloak/keycloak:26.4` | 8080 | realm JSON, `keycloak/theme/daph`, `entrypoint.sh`, `brand/` | postgres, keycloak-db |
| `keycloak-sync` | `quay.io/keycloak/keycloak:26.4` (one-shot `kcadm.sh`) | — | `keycloak/sync-realm.sh` | keycloak |
| `fbmcp-c` | `../fbmcp-c` with `fbmcp-c/Dockerfile`, plus the `fbmcp-w` image | 5080 | `licenses/` | postgres, keycloak |
| `daph` | `../daph` with `daph/Dockerfile` (node build, nginx runtime) | 4200 | `licenses/`, `brand/` | fbmcp-c |
| `fbmcp-query` | `../fbmcp-ai/mcp/fbmcp-query` | 5090 | — | fbmcp-c |
| `fbmcp-admin` | `../fbmcp-ai/mcp/fbmcp-admin` | 5110 | — | fbmcp-c |
| `fbmcp-assist` | `../fbmcp-ai/assist/fbmcp-assist` | 5100 | `assist_data` | fbmcp-query |
| `fbmcp-w` | `../fbmcp-w` with `../fbme`, `../fbmp`, `../fbmdr` | (fbmcp-c's) | `agent_data`, `input/`, `licenses/` | fbmcp-c |
| `proxy` (profile `proxy`) | `caddy:2.10` | 80, 443 | `proxy/Caddyfile`, `caddy_data`, `caddy_config` | the six services it forwards to |

Ports are the defaults; each one is a variable in `.env` (see `.env.example`). `BIND_ADDRESS` publishes them on one host
address only.

## Public URLs

Browsers and MCP clients reach the services at the public URLs in `.env` (`DAPH_URL`, `FBMCPC_URL`, `KEYCLOAK_URL`,
`FBMCP_QUERY_URL`, `FBMCP_ADMIN_URL`, `FBMCP_ASSIST_URL`). The default of each is `http://localhost:<port>`. Services
reach each other by container name instead (`http://keycloak:8080`, `http://fbmcp-c:5080`), so the public URLs only
decide what is handed out:

- `KEYCLOAK_URL` is Keycloak's `KC_HOSTNAME`, so it is the issuer in every token, and every service's
  `Keycloak:Authority` is built from it. They must be equal, or the services reject the tokens.
- `DAPH_URL` is the CORS origin of fbmcp-c and fbmcp-assist, and the redirect URI of the realm's `fbmcp-portal`
  client. The realm file reads it as the placeholder `${DAPH_URL}` on the first import; `keycloak-sync` sets it on
  every start after that.
- daph's `config.json` gets `FBMCPC_URL`, `KEYCLOAK_URL` and `FBMCP_ASSIST_URL`.
- fbmcp-query and fbmcp-admin give MCP clients their own URL (`Mcp:PublicUrl`) for sign-in.

With the `proxy` profile, Caddy serves one site per public URL and gets its certificate. Keycloak then trusts the
proxy's `X-Forwarded-*` headers (`KEYCLOAK_PROXY_HEADERS=xforwarded`).

## How the images are built

```mermaid
flowchart LR
  subgraph repos["Sibling repositories"]
    rme["fbme"]
    rmp["fbmp"]
    rmdr["fbmdr"]
    rw["fbmcp-w"]
    rc["fbmcp-c"]
    rd["daph"]
    rai["fbmcp-ai"]
  end
  subgraph images["Images (ghcr.io/fbmcp/*:FBMCP_VERSION)"]
    iw["fbmcp-w<br/>NativeAOT fbmcp + runtimes/<br/>(libfbme, libfbmp, libfbmdr)"]
    ic["fbmcp-c<br/>aspnet + /app/fbmcp-w"]
    id["daph<br/>nginx + dist/daph/browser"]
    iq["fbmcp-query"]
    ia["fbmcp-admin"]
    ias["fbmcp-assist"]
  end
  rme & rmp & rmdr & rw --> iw
  rc --> ic
  iw -- "additional context fbmcp_w" --> ic
  rd --> id
  rai --> iq & ia & ias
```

- `docker compose up --build` builds every image from the sibling checkouts.
- A release bundle pulls the same images from the registry instead (`FBMCP_REGISTRY`, `FBMCP_VERSION`).
- `components.json` pins the tag of each repository a release is built from. The fbmcp-docker tag must equal its
  `version`.

## Start-up

```mermaid
sequenceDiagram
  autonumber
  participant PG as postgres
  participant KDB as keycloak-db
  participant KC as keycloak
  participant KS as keycloak-sync
  participant C as fbmcp-c
  participant D as daph (nginx)
  participant W as fbmcp-w (demo agent)

  PG->>PG: initdb (C.UTF-8), healthy
  KDB->>PG: create role and database keycloak if missing, set password
  KC->>KC: install daph theme with BRAND_*
  KC->>PG: start (production mode), schema in database keycloak
  KC->>KC: import realm if it does not exist, healthy
  KS->>KC: kcadm: fbmcp-portal redirect URIs (DAPH_URL), client secrets
  C->>PG: migrate (Database:MigrateOnStartup)
  C->>C: read /licenses, healthy (/health/ready)
  D->>D: entrypoint writes config.json<br/>(API_URL, KEYCLOAK_*, ASSIST_URL, brand)
  D->>D: nginx serves the portal, /config.json, /daph.lic
  W->>C: wait for /health/ready
  alt no FBMCP_API_TOKEN
    W->>KC: password grant (bootstrap user)
    W->>C: POST /api/v1/agents (register the instance)
    W->>C: POST /api/v1/agents/{id}/credentials
    C-->>W: agent token
  end
  W->>W: fbmcp validate, then fbmcp serve
```

The demo agent shares fbmcp-c's network namespace, so `http://127.0.0.1:5080` is a loopback address. fbmcp-w talks
without TLS only to loopback.

## Keycloak realm

| Client | Used by | Kind |
|---|---|---|
| `fbmcp-portal` | daph | Public, code flow + PKCE |
| `fbmcp-c` | fbmcp-c | The audience, and the client roles `viewer`, `operator`, `admin` |
| `fbmcp-mcp` | fbmcp-query | Confidential, token exchange |
| `fbmcp-admin` | fbmcp-admin | Confidential, token exchange |
| `fbmcp-assist` | fbmcp-assist | Confidential, token exchange |
| `fbmcp-mcp-client` | MCP clients | Public, sign-in for assistants |

The client secrets in `fbmcp-realm.json` are placeholders, filled from `.env` (`FBMCP_*_CLIENT_SECRET`) on the first
import and set again by `keycloak-sync` on every start. The demo defaults must be replaced for a real installation.

## Release pipeline

```mermaid
flowchart LR
  tag["push tag vX.Y.Z"] --> rel["release.yml<br/>check the tag equals components.json version"]
  rel -- "calls" --> ci["ci.yml<br/>check compose, build images<br/>per platform, save them"]
  ci --> lic["issue demo licenses<br/>(fbmcp-l at its pinned tag)"]
  lic --> bundle["assemble the bundle<br/>compose, configs, licenses"]
  bundle --> pub["release.yml<br/>push images to the registry,<br/>copy component releases,<br/>checksums, GitHub release"]
```
