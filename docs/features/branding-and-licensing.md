# Branding, Portal Runtime Config, and Licensing

## 1. Unified `BRAND_*` Customization

Both the application stack (`daph` via YAML anchor `x-brand`) and the auth stack (`keycloak`) accept the same ten environment variables and mount `./brand/` read-only:

| Variable | Effect in `daph` (`daph/entrypoint.sh`) | Effect in `keycloak` (`keycloak/entrypoint.sh`) |
|---|---|---|
| `BRAND_PRESET` | `brand.preset` in `/config.json` (`prehead`/`monitoring`, `closr`/`real-estate`, `stayd`/`hotels`, `nautes`/`financials`, `scholasticOS`/`schools`) | Sets default portal name, light accent, and dark accent for the matching vertical preset when not overridden by `BRAND_NAME` / `BRAND_ACCENT` / `BRAND_ACCENT_DARK` |
| `BRAND_NAME` | `brand.name` in `/config.json` | `loginTitle` and `loginTitleHtml` in `messages_en.properties` |
| `BRAND_LOGO` | `brand.logo` (`brand/<file>`) | Light-mode logo injected into `#kc-header-wrapper` |
| `BRAND_LOGO_DARK` | `brand.logoDark` (`brand/<file>`) | Dark-mode logo (`prefers-color-scheme: dark`) |
| `BRAND_FAVICON` | `brand.favicon` (`brand/<file>`) | `<link rel="icon">` href |
| `BRAND_ACCENT` | `brand.accent` | `--accent` and auto-contrast `--accent-fg` in `brand.css` |
| `BRAND_ACCENT_DARK` | `brand.accentDark` | Dark-theme `--accent` and `--accent-fg` (falls back to `BRAND_ACCENT`) |
| `BRAND_FONT_FAMILY` | `brand.font.family` | `--login-font` and `@font-face` family |
| `BRAND_FONT_CSS` | `brand.font.css` (origin also added to `style-src` and `https:` to `font-src`) | `@import url(...)` in `brand.css` |
| `BRAND_FONT_FILE` | `brand.font.src` (`brand/<file>`) | `@font-face` `src: url("../img/brand/<file>")` |

Place custom image and font files directly inside `./brand/` and reference them by filename without the folder prefix. When all `BRAND_*` variables are empty, `daph` omits the `brand` key from `/config.json` and Keycloak displays the default `daph` theme.

## 2. `daph` Runtime Config and Content-Security-Policy

At build time (`daph/Dockerfile`), `daph/csp-hashes.mjs` scans `dist/daph/browser/index.html` for inline `<script>` tags (without `src=`), computes their SHA-256 base64 digests (`'sha256-...'`), and writes them to `/etc/nginx/csp-script-hashes`.

At container start (`daph/entrypoint.sh`), because the container filesystem is `read_only: true`, the entrypoint writes two files to `/tmp` (a 16 MB `tmpfs` mount) before starting nginx:

- **`/tmp/daph-config.json`** (served at `GET /config.json` with `Cache-Control: no-store`): Contains `separateUsers`, `apiUrl`, `assistUrl`, `authApiUrl`, `crudUrl`, `incidentsUrl`, `auth: { authority, clientId }`, and optional `brand`.
- **`/tmp/daph-security-headers.conf`** (included globally and inside `/config.json` and `/daph.lic` locations in `daph/nginx.conf`): Sets `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Frame-Options: DENY`, and a dynamic `Content-Security-Policy`:
  - `default-src 'self'`
  - `script-src 'self'` + hashes from `/etc/nginx/csp-script-hashes`
  - `style-src 'self' 'unsafe-inline'` (+ origin of `BRAND_FONT_CSS` if set)
  - `font-src 'self' data:` (+ `https:` if `BRAND_FONT_CSS` is set)
  - `img-src 'self' data: blob:`
  - `connect-src 'self'` + origins of `API_URL`, `KEYCLOAK_AUTHORITY`, and any non-empty `ASSIST_URL`, `AUTH_URL`, `CRUD_URL`, `INCIDENTS_URL`
  - `frame-src` origin of `KEYCLOAK_AUTHORITY` (+ origin of `CHANNEX_URL` if set)
  - `form-action 'self'` + origin of `KEYCLOAK_AUTHORITY`
  - `frame-ancestors 'none'; base-uri 'self'; object-src 'none'`

## 3. Licensing (`./licenses/`)

Issued `.lic` files are placed in `./licenses/` on the host and mounted read-only at `/licenses` in three containers:

- **`fbmcp-c`**: Reads licenses from `License__Dir=/licenses` (for `fbmcp-c.lic` and for the embedded workflow sandbox's `fbmcp-w.lic`, `fbme.lic`, `fbmp.lic`, `fbmdr.lic`).
- **`daph`**: `daph/nginx.conf` serves `/licenses/daph.lic` at `GET /daph.lic` (`text/plain`, `Cache-Control: no-store`). If missing, nginx returns 404 and the portal falls back to `fbmcp-c`.
- **`fbmcp-w`**: `fbmcp-w/entrypoint.sh` sets `.license.dir = "/licenses"` in `/data/fbmcp.json` (used for `fbmcp-w.lic`, `fbme.lic`, `fbmp.lic`, `fbma.lic`, `fbmq.lic`, `fbmdr.lic`).

For local multi-stack deployments, `scripts/deploy-module.sh` copies issued CI licenses for all 8 products (`daph`, `fbmcp-c`, `fbmcp-w`, `fbmdr`, `fbme`, `fbmp`, `fbma`, `fbmq`) from `fbmcp-l/<product>/issued/fbmcp-ci.lic` into `<stack>/licenses/<product>.lic` with mode `600`.
