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
| `postgres`, `keycloak-postgres` | The databases of fbmcp-c and of Keycloak (PostgreSQL 17) | not published |

Every port is published on 127.0.0.1 only. Users on other machines reach the stack only through the reverse proxy
(section 6).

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

The `preflight` service refuses to start the stack until every secret below has a new value and every public URL is
https (section 6).

| Setting | Why |
|---|---|
| `POSTGRES_PASSWORD` | The password of PostgreSQL's superuser. Only the one-shot `fbmcpc-db` uses it. |
| `FBMCPC_DB_PASSWORD` | The password of fbmcp-c's own database role (`FBMCPC_DB_USER`), which is not a superuser. |
| `KEYCLOAK_ADMIN_PASSWORD` | The password of Keycloak's admin console. Set before the first start; after that, change it in the console and here together. |
| `KEYCLOAK_DB_PASSWORD` | The password of Keycloak's own database. |
| `FBMCP_AUDIT_KEY` | The key that signs the agent's audit trail (32 characters or more). |
| `FBMCP_MCP_CLIENT_SECRET`, `FBMCP_ASSIST_CLIENT_SECRET`, `FBMCP_ADMIN_CLIENT_SECRET` | The secrets of the Keycloak clients `fbmcp-mcp`, `fbmcp-assist` and `fbmcp-admin` (32 characters or more). Keycloak gets them from here on every start. |

Make each one with `openssl rand -hex 32`. Every other setting, for every component, is in
[CONFIGURATION.md](CONFIGURATION.md).

## 4. Licenses

No license ships with the stack. Put the license files you were issued in `licenses/`, one per product
(`fbmcp-c.lic`, `daph.lic`, `fbmcp-w.lic`, `fbme.lic`, `fbmp.lic`, `fbmdr.lic`; `licenses/README.md`). Without a
usable fbmcp-c license, fbmcp-c is not ready and the services that wait for it do not start.

## 5. Start

```sh
docker compose --profile proxy up -d     # section 6 sets the URLs first
docker compose ps                        # every service "healthy" (fbmcp-w has no health check)
```

If the stack does not start, `docker compose logs preflight` says which setting to change.

### The first users

The realm has no users. Create them in Keycloak's admin console, which is reachable only from the server itself:
open an SSH tunnel (`ssh -L 8080:127.0.0.1:8080 server`) and go to http://localhost:8080/admin. In the realm
`fbmcp`, add each user and give them a role of the client `fbmcp-c`: `viewer`, `operator` or `admin`.

At the first sign-in each new user sets up a one-time password (an authenticator app); Keycloak asks for it at every
sign-in after that. Passwords need 12 characters or more. Five wrong passwords lock the account for a while.

### The agent

The bundled agent `fbmcp-w` needs a token; without one it stops at once. Sign in to the portal as an
admin, create the agent under Agents with the id in `FBMCP_INSTANCE_ID`, create a token, and put it in
`FBMCP_API_TOKEN` in `.env`. Usually agents run on the machines that hold the archives instead (fbmcp-w's own
package, section 8).

Put archives (`*.cab`, `*.zip`) or workbooks (`*.xlsx`) in `input/`. The agent picks them up within about a minute and runs every workflow that reads them.

## 6. Running on a server

Production runs behind the bundled reverse proxy (Caddy, the `proxy` profile). It is the only part reachable from
the network: it serves every service over HTTPS on ports 80 and 443, gets the certificates from Let's Encrypt, adds
security headers, limits request sizes, and keeps Keycloak's admin console and master realm off the network.

1. Create one DNS name per service, each pointing at the server.
2. Open ports 80 and 443 in the firewall, and no other port.
3. In `.env`:

   ```sh
   DAPH_URL=https://portal.example.com
   FBMCPC_URL=https://api.example.com
   KEYCLOAK_URL=https://auth.example.com
   FBMCP_QUERY_URL=https://mcp.example.com
   FBMCP_ADMIN_URL=https://admin-mcp.example.com
   FBMCP_ASSIST_URL=https://assist.example.com
   KEYCLOAK_PROXY_HEADERS=xforwarded
   ```

4. Start with the profile: `docker compose --profile proxy up -d`.

### With your own reverse proxy

Set the URLs and `KEYCLOAK_PROXY_HEADERS=xforwarded` as above, and start without the profile. If your proxy runs on
another machine, set `BIND_ADDRESS` to the address it reaches, and allow only that machine in the firewall. Forward
each host name to the service's port, and send the `X-Forwarded-For`, `X-Forwarded-Proto` and `X-Forwarded-Host`
headers to Keycloak. Copy the headers, size limits and blocked Keycloak paths from `proxy/Caddyfile`.

## 7. Upgrade

1. Unpack the new bundle next to the old one and copy your `.env`, `licenses/`, `brand/` and `input/` across.
2. `docker compose pull` (or `docker load` the new image archive).
3. `docker compose up -d`. fbmcp-c migrates the database on start.

The data stays in the Docker volumes `pgdata` (fbmcp-c), `kcdata` (Keycloak's users and settings), `agent_data` and
`assist_data`.

From a release before the security hardening of 2026-12, start again from empty volumes
(`docker compose down -v`): Keycloak moved to its own database, and the services run as non-root users.

## 8. Other ways to install

The same release holds every component on its own, for installs without Docker (for example fbmcp-c as a
Windows service, or fbmcp-w on a Windows or Linux machine): `<component>-X.Y.Z-<platform>.tar.gz` or `.zip`.
Each has its own README inside. The checksums of every file are in `fbmcp-docker-X.Y.Z-SHA256SUMS.txt`.
