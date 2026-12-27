# Real-Estate Cloud

`docker-compose.real-estate.yml` is an override that installs only what real estate uses, for users who are strangers to each other. `docker-compose.yml` on its own is unchanged.

```bash
docker compose -f docker-compose.yml -f docker-compose.real-estate.yml up -d
```

## Services

| Installed | Not installed |
| :--- | :--- |
| `daph`, `fbmcp-c`, `postgres`, `fbmcp-w`, `fbmcp-assist`, `fbmcp-query`, `fbmcp-crud-real-estate`, `fbmcp-houses-mcp`, `fbmcp-ml`, and the one-time `preflight`, `fbmcpc-db`, `fbmcp-crud-db` | `fbmcp-crud-monitoring`, `fbmcp-crud-monitoring-db` (profile `monitoring`), `fbmcp-admin` (profile `staff`) |

With `--profile proxy`, Caddy has no site for the services that are not installed: the override mounts an empty folder over `proxy/sites`. To reach `fbmcp-admin`, start it with `--profile staff` and use its port on the host.

## Settings the override makes

| Service | Setting |
| :--- | :--- |
| `fbmcp-c` | `Access__SeparateUsers=true`, `Monitoring__Enabled=false`, `Alerts__IncidentsBaseUrl` empty |
| `daph` | `SEPARATE_USERS=true`, `INCIDENTS_URL` empty, `CRUD_URL` always set |
| `fbmcp-assist` | `Query__HousesMcpUrl` always set |
| `fbmcp-w` | `FBMCP_WORKFLOWS` from `.env`, without the monitoring default |
| `preflight` | `FBMCP_AREA=real-estate`: `FBMCP_CRUD_URL` is required and `FBMCP_ADMIN_URL` is not |

## Its own sign-in

`docker-compose.auth.real-estate.yml` layered on `docker-compose.auth.yml`, under its own project name, gives a second Keycloak with its own database, users and volume. An account there is no account in any other portal.

```bash
cp .env.auth.example .env.auth.real-estate
docker compose -p fbmcp-auth-real-estate --env-file .env.auth.real-estate \
  -f docker-compose.auth.yml -f docker-compose.auth.real-estate.yml up -d
```

In `.env.auth.real-estate`, set new secrets, `KEYCLOAK_URL`, `FBMCP_AUTH_URL` and `DAPH_URL` of the real-estate cloud, and `KEYCLOAK_PORT` and `FBMCP_AUTH_PORT` that no other sign-in on the host uses. Use the same `KEYCLOAK_URL`, `FBMCP_AUTH_URL` and `FBMCP_AUTH_SERVICE_SECRET` in the application's `.env`, with `KEYCLOAK_UPSTREAM`, `FBMCP_AUTH_UPSTREAM` and `FBMCP_AUTH_SERVICE_URL` pointing at those ports. Git ignores every `.env.*` file except the two examples.
