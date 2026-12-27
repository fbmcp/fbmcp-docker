# Reverse Proxy (`proxy/Caddyfile`)

The optional `proxy` service runs `caddy:2.10` when `docker compose --profile proxy up -d` is used. It is the network entry point for production deployments, terminating TLS on ports `80` and `443` (TCP and UDP) and forwarding traffic to application services on the `edge` network and to the auth stack via configured upstream URLs.

## Network and Hardening

- **Fixed IP**: Attached to `edge` with static IPv4 `${PROXY_ADDRESS:-172.30.80.10}` on `${EDGE_SUBNET:-172.30.80.0/24}`. `fbmcp-c` trusts only this IP via `ForwardedHeaders__KnownProxies__0`.
- **Capabilities & filesystem**: Inherits `x-hardened` (`cap_drop: [ALL]`, `no-new-privileges:true`), adds only `NET_BIND_SERVICE`, and runs with `read_only: true` and `mem_limit: 256m`.
- **Volumes**: Mounts `./proxy/Caddyfile:/etc/caddy/Caddyfile:ro`, `./proxy/sites:/etc/caddy/sites:ro` (the `fbmcp-admin` and incidents sites, imported by the Caddyfile), `caddy_data:/data` (certificates), and `caddy_config:/config`.

## Security Header Snippets

`proxy/Caddyfile` defines two reusable header snippets:

- **`(security)`** (applied to all 10 sites):
  - `Strict-Transport-Security "max-age=31536000; includeSubDomains"`
  - `X-Content-Type-Options "nosniff"`
  - `Referrer-Policy "strict-origin-when-cross-origin"`
  - `-Server` (strips the `Server` header)
- **`(noframes)`** (applied to all API/MCP sites; omitted on `daph` which sets its own CSP, and on `keycloak` because `keycloak-js` uses hidden iframes):
  - `Content-Security-Policy "frame-ancestors 'none'"`
  - `X-Frame-Options "DENY"`

## Site Routing Table

| Site Address Variable | Upstream Target | Snippets | Max Request Body | Blocked Paths (404) |
|---|---|---|---|---|
| `{$DAPH_URL}` | `daph:8080` | `security` | `1MB` | — |
| `{$KEYCLOAK_URL}` | `{$KEYCLOAK_UPSTREAM}` | `security` | `1MB` | `/admin`, `/admin/*`, `/realms/master`, `/realms/master/*` |
| `{$FBMCP_AUTH_URL}` | `{$FBMCP_AUTH_UPSTREAM}` | `security`, `noframes` | `1MB` | — |
| `{$FBMCPC_URL}` | `fbmcp-c:5080` | `security`, `noframes` | `33MB` | — |
| `{$FBMCP_QUERY_URL}` | `fbmcp-query:5090` | `security`, `noframes` | `1MB` | — |
| `{$FBMCP_ADMIN_URL}` | `fbmcp-admin:5110` | `security`, `noframes` | `4MB` | — |
| `{$FBMCP_HOUSES_URL}` | `fbmcp-houses-mcp:5140` | `security`, `noframes` | `1MB` | — |
| `{$FBMCP_ASSIST_URL}` | `fbmcp-assist:5100` | `security`, `noframes` | `1MB` | `/internal`, `/internal/*` |
| `{$FBMCP_CRUD_URL}` | `fbmcp-crud-real-estate:5130` | `security`, `noframes` | `1MB` | — |
| `{$FBMCP_INCIDENTS_URL}` | `fbmcp-crud-monitoring:5130` | `security`, `noframes` | `1MB` | — |

`fbmcp-ml` has no Caddy site and is not on the `edge` network.

## TLS Certificates

For public `https://` hostnames reachable on ports 80 and 443, Caddy obtains and renews Let's Encrypt certificates automatically in `caddy_data`. For custom certificates, add `tls /certs/cert.pem /certs/key.pem` to a site block and mount the certificate directory at `/certs` on the `proxy` service.
