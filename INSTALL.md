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
| `KEYCLOAK_ADMIN_PASSWORD` | The password of Keycloak's admin console. Set before the first start; after that, change it in the console and here together. |
| `KEYCLOAK_DB_PASSWORD` | The password of Keycloak's database user. |
| `KEYCLOAK_BOOTSTRAP_USER`, `KEYCLOAK_BOOTSTRAP_PASSWORD` | The portal admin (realm user) that fbmcp-w signs in as once, to register itself. Must match a user with the `admin` role after you change the demo users. |
| `FBMCP_AUDIT_KEY` | The key that signs the agent's audit trail (32 characters or more). |
| `FBMCP_MCP_CLIENT_SECRET`, `FBMCP_ASSIST_CLIENT_SECRET`, `FBMCP_ADMIN_CLIENT_SECRET` | The secrets of the Keycloak clients `fbmcp-mcp`, `fbmcp-assist` and `fbmcp-admin`. Keycloak gets them from here on every start. |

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

Sign in at http://localhost:4200. The realm in `keycloak/fbmcp-realm.json` holds demo users; for a real installation,
remove them or change their passwords in Keycloak (http://localhost:8080, admin console). Keycloak keeps its data in
PostgreSQL, so these changes stay.

Put archives (`*.cab`, `*.zip`) in `input/`. The agent picks them up on its next cycle.

## 6. Running on a server

The addresses above work only on the machine that runs Docker. For users on other machines, set the public URLs in
`.env`: the address each service is reached at, without a trailing slash. Every setting is in
[CONFIGURATION.md](CONFIGURATION.md#public-urls).

### Without a reverse proxy

The services keep their own ports, over plain HTTP. Use this only on a trusted network.

```sh
DAPH_URL=http://server.example.com:4200
FBMCPC_URL=http://server.example.com:5080
KEYCLOAK_URL=http://server.example.com:8080
FBMCP_QUERY_URL=http://server.example.com:5090
FBMCP_ADMIN_URL=http://server.example.com:5110
FBMCP_ASSIST_URL=http://server.example.com:5100
```

To publish the ports on one address of the server only, set `BIND_ADDRESS`, for example `BIND_ADDRESS=10.0.0.5`.

### With the bundled reverse proxy (HTTPS)

The `proxy` profile adds Caddy, which serves every service over HTTPS on ports 80 and 443 and gets the certificates
from Let's Encrypt.

1. Create one DNS name per service, each pointing at the server.
2. Open ports 80 and 443 in the firewall.
3. In `.env`:

   ```sh
   DAPH_URL=https://portal.example.com
   FBMCPC_URL=https://api.example.com
   KEYCLOAK_URL=https://auth.example.com
   FBMCP_QUERY_URL=https://mcp.example.com
   FBMCP_ADMIN_URL=https://admin-mcp.example.com
   FBMCP_ASSIST_URL=https://assist.example.com
   KEYCLOAK_PROXY_HEADERS=xforwarded
   BIND_ADDRESS=127.0.0.1
   ```

4. Start with the profile: `docker compose --profile proxy up -d`.

### With your own reverse proxy

Set the URLs as in the HTTPS example, `KEYCLOAK_PROXY_HEADERS=xforwarded` and `BIND_ADDRESS=127.0.0.1` (or an address
your proxy reaches), and start without the profile. Forward each host name to the service's port, and send the
`X-Forwarded-For`, `X-Forwarded-Proto` and `X-Forwarded-Host` headers to Keycloak. `proxy/Caddyfile` shows which name
goes to which service.

## 7. Upgrade

1. Unpack the new bundle next to the old one and copy your `.env`, `licenses/`, `brand/` and `input/` across.
2. `docker compose pull` (or `docker load` the new image archive).
3. `docker compose up -d`. fbmcp-c migrates the database on start.

The data stays in the Docker volumes `pgdata` (also Keycloak's users and settings), `agent_data` and `assist_data`.

## 8. Other ways to install

The same release holds every component on its own, for installs without Docker (for example fbmcp-c as a
Windows service, or fbmcp-w on a Windows or Linux machine): `<component>-X.Y.Z-<platform>.tar.gz` or `.zip`.
Each has its own README inside. The checksums of every file are in `fbmcp-docker-X.Y.Z-SHA256SUMS.txt`.
