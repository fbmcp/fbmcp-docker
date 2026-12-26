# Keycloak Realm and Theme (`keycloak/`)

Keycloak 26.4 runs in `docker-compose.auth.yml` with three components under `keycloak/`: the initial realm import (`fbmcp-realm.json`), the branded login theme installer (`entrypoint.sh` + `theme/daph/`), and the startup synchronization script (`sync-realm.sh`).

## 1. Initial Realm Import (`keycloak/fbmcp-realm.json`)

Mounted at `/opt/keycloak/data/import/fbmcp-realm.json` and imported by `kc.sh start --import-realm` only when the `fbmcp` realm does not yet exist in PostgreSQL.

### Realm Settings

- `realm`: `fbmcp`, `loginTheme`: `daph`, `sslRequired`: `external`, `registrationAllowed`: `false`, `resetPasswordAllowed`: `false`, `loginWithEmailAllowed`: `true`, `duplicateEmailsAllowed`: `false`.
- **Brute-force protection**: `bruteForceProtected: true`, `permanentLockout: false`, `failureFactor: 5`, `waitIncrementSeconds: 60`, `maxFailureWaitSeconds: 900`, `maxDeltaTimeSeconds: 43200`, `quickLoginCheckMilliSeconds: 1000`, `minimumQuickLoginWaitSeconds: 60`.
- **Password policy**: `length(12) and notUsername and notEmail and passwordHistory(5)`.
- **Tokens & sessions**: `accessTokenLifespan: 300`, `ssoSessionIdleTimeout: 1800`, `ssoSessionMaxLifespan: 36000`, `offlineSessionIdleTimeout: 86400`, `offlineSessionMaxLifespanEnabled: true`, `offlineSessionMaxLifespan: 604800`, `revokeRefreshToken: true`, `refreshTokenMaxReuse: 0`.
- **Events & OTP**: `eventsEnabled: true`, `eventsExpiration: 7776000` (90 days), `adminEventsEnabled: true`, `adminEventsDetailsEnabled: false`; TOTP `HmacSHA1`, 6 digits, 30s period.
- **Client roles on `fbmcp-a`**: `viewer`, `operator`, `admin`.

### Clients Defined

| Client ID | Type | Flow / Purpose | Audience Mappers |
|---|---|---|---|
| `fbmcp-a` | Confidential (`client-secret`, service account, `standard.token.exchange.enabled=true`) | Token validation, RFC 8693 token exchange, user/role queries. Secret from `${FBMCP_AUTH_CLIENT_SECRET}`. | `fbmcp-a`, `fbmcp-mcp`, `fbmcp-c`, `fbmcp-assist`, `fbmcp-crud` |
| `fbmcp-c` | Bearer-only | Target audience for `fbmcp-c`. | — |
| `fbmcp-crud` | Bearer-only | Target audience for `fbmcp-crud-*` APIs. | — |
| `fbmcp-portal` | Public (`standardFlowEnabled`, PKCE `S256`) | Browser sign-in for `daph` (`${DAPH_URL}/*`). | `fbmcp-c`, `fbmcp-assist`, `fbmcp-crud` |
| `fbmcp-mcp` | Confidential (`fullScopeAllowed`) | `fbmcp-query` MCP server audience. | `fbmcp-c` |
| `fbmcp-admin` | Confidential (`fullScopeAllowed`) | `fbmcp-admin` MCP server audience. | `fbmcp-c`, `fbmcp-assist` |
| `fbmcp-assist` | Confidential (`fullScopeAllowed`) | `fbmcp-assist` backend audience. | `fbmcp-mcp`, `fbmcp-c` |
| `fbmcp-mcp-client` | Public (`standardFlowEnabled`, PKCE `S256`) | External MCP clients (`http://localhost:*`, `http://127.0.0.1:*`). | `fbmcp-mcp` (+ optional `fbmcp-admin` scope) |

## 2. Startup Realm Sync (`keycloak/sync-realm.sh`)

Because Keycloak only imports `fbmcp-realm.json` once, `keycloak-sync` runs `sync-realm.sh` via `kcadm.sh` against `http://keycloak:8080` on every `docker compose up` after `keycloak` is healthy. It preserves existing users and role assignments while enforcing:

1. **Realm security settings & TOTP**: Re-applies SSL, brute-force, password policy, token/session lifetimes, events, and enables `CONFIGURE_TOTP` as a default required action.
2. **Portal URLs**: Sets `fbmcp-portal` `redirectUris` (`<url>/*`) and `webOrigins` (`<url>`) from `DAPH_URL` plus every comma-separated URL in `PORTAL_URLS`, and disables `directAccessGrantsEnabled` on both `fbmcp-portal` and `fbmcp-mcp-client`.
3. **`fbmcp-crud` client & mapper**: Creates bearer-only client `fbmcp-crud` and adds `fbmcp-crud-audience` mapper to `fbmcp-portal` if missing.
4. **`fbmcp-a` client & roles**: Creates or updates `fbmcp-a` with `FBMCP_AUTH_CLIENT_SECRET`, enables `serviceAccountsEnabled=true` and `standard.token.exchange.enabled=true`, ensures all 5 audience mappers (`fbmcp-mcp`, `fbmcp-c`, `fbmcp-assist`, `fbmcp-crud`, `fbmcp-a`), ensures roles `viewer`, `operator`, and `admin`, grants `realm-management` roles `view-users` and `manage-users` to `fbmcp-a`'s service account, and copies any legacy `fbmcp-c` client role assignments on existing users over to `fbmcp-a`.
5. **Optional `fbmcp-admin` scope**: Creates client scope `fbmcp-admin` (with `fbmcp-admin-audience` mapper and `fbmcp-a` role scope mappings), attaches it as an optional scope on `fbmcp-mcp-client`, and sets `fullScopeAllowed=true` on `fbmcp-mcp-client`.
6. **Optional `fbmcp-headless` client**: When `FBMCP_HEADLESS_CLIENT_SECRET` is set, creates/updates confidential service-account client `fbmcp-headless` with audiences `fbmcp-c`, `fbmcp-crud`, `fbmcp-mcp`, `fbmcp-admin` and assigns `FBMCP_HEADLESS_ROLE` (default `operator`) from `fbmcp-a` to its service account.
7. **Master realm admin URL**: Sets `realms/master` `attributes.frontendUrl` to `${KEYCLOAK_ADMIN_URL:-http://localhost:${KEYCLOAK_PORT:-8080}}`.

## 3. Login Theme (`keycloak/theme/daph/` and `keycloak/entrypoint.sh`)

`theme/daph/login/theme.properties` extends `keycloak.v2`, imports `common/keycloak`, loads `css/styles.css`, `css/daph.css`, `css/brand.css`, and `js/brand.js`, and bundles `fonts/outfit.woff2`, `img/favicon.svg`, and `img/mark.svg`.

On every container start, `keycloak/entrypoint.sh`:
1. Copies `/opt/keycloak/daph-theme` to `/opt/keycloak/themes/daph` and copies `/brand/.` (if mounted) into `resources/img/brand/`.
2. Generates `resources/css/brand.css` with optional `@import` (`BRAND_FONT_CSS`), `@font-face` (`BRAND_FONT_FAMILY` + `BRAND_FONT_FILE`), `--login-font`, `--accent`, and computed `--accent-fg` (`#0a0a0a` or `#fafafa` based on relative luminance threshold) for light and dark (`html:root.pf-v5-theme-dark`) themes.
3. Generates `resources/js/brand.js` to swap the favicon and prepend the light/dark logo into `#kc-header-wrapper` (reacting to `prefers-color-scheme: dark`).
4. Generates `messages/messages_en.properties` (`loginTitle`, `loginTitleHtml`, omitting text if a logo is set without `BRAND_NAME`).
5. Unsets `KC_PROXY_HEADERS` if empty (Keycloak rejects an empty string) and executes `/opt/keycloak/bin/kc.sh "$@"`.
