# Installing fbmcp from a Release

The compose bundle runs a released version of fbmcp with Docker. It holds no source code and builds nothing: it runs the release's images.

There are two deployments. Each has its own settings file:

| Deployment | Compose file | Settings | Holds |
|---|---|---|---|
| Sign-in | `docker-compose.auth.yml` | `.env.auth` | Keycloak, its database and `fbmcp-a` |
| Application | `docker-compose.yml` | `.env` | The portal, the APIs, the assistant, the agent and their database |

## 1. Requirements

- Docker Engine with Compose v2.24.4 or newer, on `linux/amd64` or `linux/arm64`.
- The default CPU limits assume 10 CPUs. On a smaller server, lower `FBMCP_CPUS` (the agent, `5.5`) first.
- One DNS name for each service, pointing at the server, and ports 80 and 443 open in the firewall.

## 2. Images

With access to the registry, Docker pulls the images at the first start. Without it, load the release's image archive for the server:

```bash
docker load -i fbmcp-docker-images-X.Y.Z-linux-x64.tar.gz
```

For `linux/arm64`, use the archive that ends in `linux-arm64`.

## 3. Settings

```bash
cp .env.auth.example .env.auth
cp .env.example .env
```

1. Give every empty secret in both files a new value from `openssl rand -hex 32`. `FBMCP_AUTH_SERVICE_SECRET` is the same in both files.
2. Set every public URL to its `https://` address. `KEYCLOAK_URL`, `FBMCP_AUTH_URL` and `DAPH_URL` are the same in both files.
3. In `.env.auth`, set `KEYCLOAK_PROXY_HEADERS=xforwarded`.
4. In `.env`, set `KEYCLOAK_UPSTREAM` and `FBMCP_AUTH_UPSTREAM` to the address and ports of the server that runs the sign-in deployment, for example `http://10.0.0.10:8080` and `http://10.0.0.10:5120`. The proxy runs in a container, so `127.0.0.1` does not reach them.
5. Allow only the application server to reach ports 8080 and 5120. The sign-in deployment opens them on every address (`AUTH_BIND_ADDRESS`).

The `preflight` service of each deployment stops the start while a secret or a URL is missing. Every setting is in [docs/features/configuration-reference.md](./docs/features/configuration-reference.md).

## 4. Licenses

Put the license files you were issued in `licenses/` ([licenses/README.md](./licenses/README.md)). Without a valid `fbmcp-c.lic`, `fbmcp-c` is not ready and the services that wait for it do not start.

## 5. Start

Start the sign-in first:

```bash
docker compose -p fbmcp-auth --env-file .env.auth -f docker-compose.auth.yml up -d
```

```bash
docker compose --profile proxy up -d
```

The proxy gets the HTTPS certificates and is the only part of the application that is reachable from the network. If a deployment does not start, its `preflight` log names the setting to change:

```bash
docker compose logs preflight
```

For the real-estate cloud, see [docs/features/real-estate-cloud.md](./docs/features/real-estate-cloud.md). For guests' reviews with sorting and suggested replies, see [docs/features/review-models.md](./docs/features/review-models.md).

## 6. First Users

A new installation has no users. Keycloak's admin console is not served by the proxy. Open it through an SSH tunnel:

```bash
ssh -L 8080:127.0.0.1:8080 server
```

Go to `http://localhost:8080/admin`. In the realm `fbmcp`, add each user and give them one role of the client `fbmcp-a`: `viewer`, `operator` or `admin`.

A password has at least 12 characters. At the first sign-in, each user sets up an authenticator app for one-time codes. Five wrong passwords lock the account for a while.

## 7. The Agent

The agent `fbmcp-w` stops at once without a token. Sign in to the portal as an admin, open the agents page in the settings, create an agent with the id in `FBMCP_INSTANCE_ID`, and create a token for it. Put the token in `FBMCP_API_TOKEN` in `.env`, and start the application again. The agent reads the files in `input/`.

## 8. Upgrade

1. Unpack the new bundle in a new folder with the same name as the old one had, or pass the old project name with `-p`. Docker finds the data by the project name.
2. Copy `.env`, `.env.auth`, `sources.env` if there is one, `licenses/`, `brand/` and `input/` into it.
3. If `FBMCP_VERSION` is set in the copied files, change it to the new version.
4. Start both deployments as in section 5. `fbmcp-c` updates its database at the start.

Make a backup of both databases before an upgrade.
