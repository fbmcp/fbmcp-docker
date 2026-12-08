<!-- Copyright (c) 2026 Ioannis Brant-Ioannidis -->
<!-- SPDX-License-Identifier: MIT -->

# fbmcp-docker architecture

fbmcp-docker is the installation of the fbmcp server side. It has no application code of its own. It holds:

- `docker-compose.yml`: nine services, three one-shot jobs (`preflight`, `fbmcpc-db`, `keycloak-sync`), the reverse
  proxy (profile `proxy`), their settings, ports, networks, volumes, limits and start order.
- One folder per image with its `Dockerfile` (and an `entrypoint.sh` where start-up needs work).
- `keycloak/`: the `fbmcp` realm, daph's sign-in theme, and `keycloak-sync`'s script (`sync-realm.sh`).
- `preflight/check.sh`: refuses default secrets and non-https URLs.
- `postgres/app-role.sql`: fbmcp-c's own non-superuser database role.
- `proxy/Caddyfile`: the reverse proxy's sites, one per public URL.
- `licenses/`, `brand/`, `input/`: files mounted into the containers.
- `components.json`: the release version and the tag of every repository it is built from.
- `.github/workflows/`: CI builds every image and a release bundle; release pushes the images.
- `.github/dependabot.yml`: weekly updates of the pinned base image digests.

The whole system is described in daph's [system architecture](../../daph/docs/system.md). Settings:
[CONFIGURATION.md](../CONFIGURATION.md). Installing from a release: [INSTALL.md](../INSTALL.md).

## Services

```mermaid
flowchart TB
  subgraph edge["network edge"]
    px["proxy :80 :443 (profile proxy)<br/>caddy 2.10: HTTPS, HSTS, size limits,<br/>no Keycloak admin"]
    d["daph :4200 → nginx :8080 (uid 101)<br/>CSP from entrypoint.sh"]
  end
  subgraph app["network app"]
    kc["keycloak :8080<br/>keycloak 26.4, start (production)"]
    ks["keycloak-sync (one-shot)<br/>realm security settings, clients"]
    c["fbmcp-c :5080 (uid app)<br/>+ fbmcp-w binary for the sandbox"]
    q["fbmcp-query :5090"]
    a["fbmcp-admin :5110<br/>operators and admins only"]
    as["fbmcp-assist :5100<br/>volume assist_data"]
    w["fbmcp-w (bundled agent)<br/>network_mode: service:fbmcp-c<br/>runs only with FBMCP_API_TOKEN"]
  end
  subgraph data["network data (internal)"]
    pg["postgres<br/>volume pgdata, not published"]
    cdb["fbmcpc-db (one-shot)<br/>non-superuser role for fbmcp-c"]
  end
  subgraph kcdata["network kcdata (internal)"]
    kpg["keycloak-postgres<br/>volume kcdata, not published"]
  end
  pf["preflight (one-shot, no network)<br/>secrets and https check"]
  browser(["Browser"])
  mcp(["MCP clients"])
  llm(["Model server"])

  pg -- "after" --> pf
  kpg -- "after" --> pf
  cdb -- "after postgres healthy" --> pg
  kc -- "after keycloak-postgres healthy" --> kpg
  ks -- "after keycloak healthy, kcadm" --> kc
  c -- "after fbmcpc-db, keycloak" --> cdb
  c --> kc
  d -- "after fbmcp-c healthy" --> c
  q & a -- "after fbmcp-c healthy" --> c
  as -- "after fbmcp-query healthy" --> q
  w -- "after fbmcp-c healthy,<br/>http://127.0.0.1:5080 (loopback)" --> c
  a --> as
  as --> c
  browser & mcp --> px
  px -.-> d & c & kc & q & a & as
  as --> llm
```

| Service | Image built from | Port | Mounts | Waits for |
|---|---|---|---|---|
| `preflight` | `postgres:17` (one-shot `sh`) | — | `preflight/check.sh` | — |
| `postgres` | `postgres:17` | not published | `pgdata` | preflight |
| `fbmcpc-db` | `postgres:17` (one-shot `psql`) | — | `postgres/app-role.sql` | postgres |
| `keycloak-postgres` | `postgres:17` | not published | `kcdata` | preflight |
| `keycloak` | `quay.io/keycloak/keycloak:26.4` | 8080 | realm JSON, `keycloak/theme/daph`, `entrypoint.sh`, `brand/` | keycloak-postgres |
| `keycloak-sync` | `quay.io/keycloak/keycloak:26.4` (one-shot `kcadm.sh`) | — | `keycloak/sync-realm.sh` | keycloak |
| `fbmcp-c` | `../fbmcp-c` with `fbmcp-c/Dockerfile`, plus the `fbmcp-w` image | 5080 | `licenses/` | fbmcpc-db, keycloak |
| `daph` | `../daph` with `daph/Dockerfile` (node build, unprivileged nginx) | 4200 | `licenses/`, `brand/` | fbmcp-c |
| `fbmcp-query` | `../fbmcp-ai/mcp/fbmcp-query` | 5090 | — | fbmcp-c |
| `fbmcp-admin` | `../fbmcp-ai/mcp/fbmcp-admin` | 5110 | — | fbmcp-c |
| `fbmcp-assist` | `../fbmcp-ai/assist/fbmcp-assist` | 5100 | `assist_data` | fbmcp-query |
| `fbmcp-w` | `../fbmcp-w` with `../fbme`, `../fbmp`, `../fbmdr` | (fbmcp-c's) | `agent_data`, `input/`, `licenses/` | fbmcp-c, keycloak-sync |
| `proxy` (profile `proxy`) | `caddy:2.10` | 80, 443 | `proxy/Caddyfile`, `caddy_data`, `caddy_config` | the six services it forwards to |

## Security

- **One way in.** Every port is published on `127.0.0.1` (`BIND_ADDRESS`); the databases are not published at all.
  Production runs behind the proxy, the only part reachable from the network.
  The proxy has a fixed address (`PROXY_ADDRESS`), and fbmcp-c believes `X-Forwarded-For` only from it, so its
  security log shows the real client address.
- **Preflight.** The stack does not start with a default or short secret, or a public URL that is
  not https (`preflight/check.sh`).
- **Least privilege.** Every container drops all Linux capabilities and cannot gain privileges (`no-new-privileges`);
  PostgreSQL keeps the five it needs to switch user, and the proxy keeps `NET_BIND_SERVICE`. The application images run
  as non-root users (`app`, uid 1654; nginx uid 101). Most containers have a read-only root file system with a tmpfs
  `/tmp`, and every container has a memory limit.
- **Separate data.** Keycloak has its own PostgreSQL. fbmcp-c signs in as a role that owns its database but is not a
  superuser. The `data` and `kcdata` networks are internal: no way out of the host, and only the services that need a
  database can reach it.
- **Realm.** `keycloak-sync` applies the realm's security settings on every start, also to an existing realm
  ([CONFIGURATION.md](../CONFIGURATION.md)). The realm holds no users until an admin creates them.
- **Pinned images.** Every base image is pinned by tag and digest (`postgres:17@sha256:…`), so a build or a pull
  always gets the bytes that were tested. Dependabot (`.github/dependabot.yml`) opens a pull request each week when a
  tag has a newer build.
- **Sandbox.** The sandbox child that fbmcp-c starts runs as fbmcp-c's own non-root user, in the same read-only
  container, under Docker's default seccomp profile. It has no separate user or container of its own, by choice.

Ports are the defaults; each one is a variable in `.env` (see `.env.example`). `BIND_ADDRESS` (default `127.0.0.1`)
publishes them on one host address only.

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
  participant PF as preflight
  participant PG as postgres
  participant CDB as fbmcpc-db
  participant KPG as keycloak-postgres
  participant KC as keycloak
  participant KS as keycloak-sync
  participant C as fbmcp-c
  participant D as daph (nginx)
  participant W as fbmcp-w (bundled agent)

  PF->>PF: secrets and https URLs
  PG->>PG: initdb (C.UTF-8), healthy
  CDB->>PG: fbmcp-c's non-superuser role owns the database
  KPG->>KPG: initdb, healthy
  KC->>KC: install daph theme with BRAND_*
  KC->>KPG: start (production mode)
  KC->>KC: import realm if it does not exist, healthy
  KS->>KC: kcadm: realm security settings, fbmcp-portal URLs (DAPH_URL),<br/>no password grant, client secrets, scope fbmcp-admin
  C->>PG: migrate as the app role (Database:MigrateOnStartup)
  C->>C: read /licenses, healthy (/health/ready)
  D->>D: entrypoint writes config.json and the CSP<br/>(API_URL, KEYCLOAK_*, ASSIST_URL, brand)
  D->>D: nginx serves the portal, /config.json, /daph.lic
  W->>C: wait for /health/ready
  W->>W: no FBMCP_API_TOKEN: stop<br/>else fbmcp validate, then fbmcp serve
```

The bundled agent shares fbmcp-c's network namespace, so `http://127.0.0.1:5080` is a loopback address. fbmcp-w talks
without TLS only to loopback.

## Keycloak realm

| Client | Used by | Kind |
|---|---|---|
| `fbmcp-portal` | daph | Public, code flow + PKCE, no password grant |
| `fbmcp-c` | fbmcp-c | The audience, and the client roles `viewer`, `operator`, `admin` |
| `fbmcp-mcp` | fbmcp-query | Confidential, token exchange |
| `fbmcp-admin` | fbmcp-admin | Confidential, token exchange |
| `fbmcp-assist` | fbmcp-assist | Confidential, token exchange |
| `fbmcp-mcp-client` | MCP clients | Public, sign-in for assistants, no password grant; optional scope `fbmcp-admin` |

The client secrets in `fbmcp-realm.json` are placeholders, filled from `.env` (`FBMCP_*_CLIENT_SECRET`) on the first
import and set again by `keycloak-sync` on every start. `preflight` refuses the published defaults.

## Release pipeline

```mermaid
flowchart LR
  tag["push tag vX.Y.Z"] --> rel["release.yml<br/>check the tag equals components.json version"]
  rel -- "calls" --> ci["ci.yml<br/>check compose, build images<br/>per platform, save them"]
  ci --> bundle["assemble the bundle<br/>compose, configs, no licenses"]
  bundle --> pub["release.yml<br/>push images to the registry,<br/>copy component releases,<br/>checksums, GitHub release"]
```
