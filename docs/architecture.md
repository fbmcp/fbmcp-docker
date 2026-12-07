<!-- Copyright (c) 2026 Ioannis Brant-Ioannidis -->
<!-- SPDX-License-Identifier: MIT -->

# fbmcp-docker architecture

fbmcp-docker is the installation of the fbmcp server side. It has no application code of its own. It holds:

- `docker-compose.yml`: eight services, their settings, ports, volumes and start order.
- One folder per image with its `Dockerfile` (and an `entrypoint.sh` where start-up needs work).
- `keycloak/`: the `fbmcp` realm and daph's sign-in theme.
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
    kc["keycloak :8080<br/>keycloak 26.4, realm import,<br/>daph sign-in theme"]
    c["fbmcp-c :5080<br/>+ fbmcp-w binary for the sandbox"]
    d["daph :4200 → nginx :80<br/>config.json written at start"]
    q["fbmcp-query :5090"]
    a["fbmcp-admin :5110"]
    as["fbmcp-assist :5100<br/>volume assist_data"]
    w["fbmcp-w (demo agent)<br/>network_mode: service:fbmcp-c<br/>volumes agent_data, input"]
  end
  browser(["Browser"])
  mcp(["MCP clients"])
  llm(["Model server<br/>host.docker.internal or cloud"])

  c -- "healthy first" --> pg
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
  as --> llm
```

| Service | Image built from | Port | Mounts | Waits for |
|---|---|---|---|---|
| `postgres` | `postgres:17` | 5432 | `pgdata` | — |
| `keycloak` | `quay.io/keycloak/keycloak:26.4` | 8080 | realm JSON, `keycloak/theme/daph`, `entrypoint.sh`, `brand/` | — |
| `fbmcp-c` | `../fbmcp-c` with `fbmcp-c/Dockerfile`, plus the `fbmcp-w` image | 5080 | `licenses/` | postgres, keycloak |
| `daph` | `../daph` with `daph/Dockerfile` (node build, nginx runtime) | 4200 | `licenses/`, `brand/` | fbmcp-c |
| `fbmcp-query` | `../fbmcp-ai/mcp/fbmcp-query` | 5090 | — | fbmcp-c |
| `fbmcp-admin` | `../fbmcp-ai/mcp/fbmcp-admin` | 5110 | — | fbmcp-c |
| `fbmcp-assist` | `../fbmcp-ai/assist/fbmcp-assist` | 5100 | `assist_data` | fbmcp-query |
| `fbmcp-w` | `../fbmcp-w` with `../fbme`, `../fbmp`, `../fbmdr` | (fbmcp-c's) | `agent_data`, `input/`, `licenses/` | fbmcp-c |

Ports are the defaults; each one is a variable in `.env` (see `.env.example`).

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
  participant KC as keycloak
  participant C as fbmcp-c
  participant D as daph (nginx)
  participant W as fbmcp-w (demo agent)

  PG->>PG: initdb (C.UTF-8), healthy
  KC->>KC: install daph theme with BRAND_*, import realm, healthy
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

The demo secrets in `docker-compose.yml` must be replaced for a real installation.

## Release pipeline

```mermaid
flowchart LR
  tag["push tag vX.Y.Z"] --> rel["release.yml<br/>check the tag equals components.json version"]
  rel -- "calls" --> ci["ci.yml<br/>check compose, build images<br/>per platform, save them"]
  ci --> lic["issue demo licenses<br/>(fbmcp-l at its pinned tag)"]
  lic --> bundle["assemble the bundle<br/>compose, configs, licenses"]
  bundle --> pub["release.yml<br/>push images to the registry,<br/>copy component releases,<br/>checksums, GitHub release"]
```
