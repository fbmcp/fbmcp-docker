<!-- Copyright (c) 2026 Ioannis Brant-Ioannidis -->
<!-- SPDX-License-Identifier: MIT -->

# Installing fbmcp from a release

This folder runs a released version of the full fbmcp stack with Docker. It needs no source code
and builds nothing: it runs the release's images.

| Service | What it is | Address |
|---|---|---|
| `daph` | The portal | http://localhost:4200 |
| `fbmcp-c` | The API (control plane) | http://localhost:5080 (health: `/health/ready`) |
| `fbmcp-query` | The MCP server for AI agents | http://localhost:5090/mcp |
| `fbmcp-admin` | The MCP server that configures the portal | http://localhost:5110/mcp |
| `fbmcp-assist` | The backend of the portal's AI mode | http://localhost:5100 |
| `fbmcp-w` | The agent that analyzes the archives in `input/` | none |
| `keycloak` | Sign-in (Keycloak 26.4) | http://localhost:8080 |
| `postgres` | The database (PostgreSQL 17) | `localhost:5432` |

## 1. Requirements

- Docker Engine 24 or newer with Compose v2.24 or newer (or Docker Desktop), on `linux/amd64` or `linux/arm64`.
- 4 CPUs and 8 GB of memory at least. The defaults assume 10 CPUs (`FBMCP_CPUS`, `FBMCPC_CPUS`, `POSTGRES_CPUS`).

## 2. Get the images

With access to the registry, nothing is needed: `docker compose up` pulls them.

Without it, load the image archive of the release for your machine:

```sh
docker load -i fbmcp-docker-images-X.Y.Z-linux-x64.tar.gz     # or ...-linux-arm64.tar.gz
```

## 3. Configure

```sh
cp .env.example .env
```

Change at least these before a real installation:

| Setting | Why |
|---|---|
| `POSTGRES_PASSWORD` | The database password. |
| `KEYCLOAK_ADMIN_PASSWORD` | The password of Keycloak's admin console. |
| `KEYCLOAK_BOOTSTRAP_USER`, `KEYCLOAK_BOOTSTRAP_PASSWORD` | The portal admin (realm user) that fbmcp-w signs in as once, to register itself. Must match a user with the `admin` role after you change the demo users. |
| `FBMCP_AUDIT_KEY` | The key that signs the agent's audit trail (32 characters or more). |
| `FBMCP_MCP_CLIENT_SECRET`, `FBMCP_ASSIST_CLIENT_SECRET` | Must match the secrets of the clients `fbmcp-mcp` and `fbmcp-assist` in `keycloak/fbmcp-realm.json`. Change both places. |

Every other setting, for every component, is in [CONFIGURATION.md](CONFIGURATION.md).

## 4. Licenses

`licenses/` comes with demo licenses for all six products, valid for 90 days from the release (the
date is in `licenses/README.md`). Replace them with the license files you were issued. Without valid
licenses the services start, but fbmcp-c reports the license as missing or expired and the agent does
not run.

## 5. Start

```sh
docker compose up -d
docker compose ps        # every service "healthy" (fbmcp-w has no health check)
```

Sign in at http://localhost:4200. The realm in `keycloak/fbmcp-realm.json` holds demo users; remove them
or change their passwords in Keycloak (http://localhost:8080, admin console) for a real installation.

Put archives (`*.cab`, `*.zip`) in `input/`. The agent picks them up on its next cycle.

## 6. Upgrade

1. Unpack the new bundle next to the old one and copy your `.env`, `licenses/`, `brand/` and `input/` across.
2. `docker compose pull` (or `docker load` the new image archive).
3. `docker compose up -d`. fbmcp-c migrates the database on start.

The data stays in the Docker volumes `pgdata`, `agent_data` and `assist_data`.

## 7. Other ways to install

The same release holds every component on its own, for installs without Docker (for example fbmcp-c as a
Windows service, or fbmcp-w on a Windows or Linux machine): `<component>-X.Y.Z-<platform>.tar.gz` or `.zip`.
Each has its own README inside. The checksums of every file are in `fbmcp-docker-X.Y.Z-SHA256SUMS.txt`.
