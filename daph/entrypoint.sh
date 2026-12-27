#!/bin/sh
set -eu

API_URL="${API_URL:-http://localhost:5080}"
KEYCLOAK_AUTHORITY="${KEYCLOAK_AUTHORITY:-http://localhost:8080/realms/fbmcp}"
KEYCLOAK_CLIENT_ID="${KEYCLOAK_CLIENT_ID:-fbmcp-portal}"
# Empty: no AI mode in the portal.
ASSIST_URL="${ASSIST_URL:-}"
AUTH_URL="${AUTH_URL:-}"
# Empty: no My houses in the real-estate workspace.
CRUD_URL="${CRUD_URL:-}"
# Empty: no opt-in Incident management in Monitoring workspaces.
INCIDENTS_URL="${INCIDENTS_URL:-}"
# true: the users are strangers to each other. Anything else: they work together.
[ "${SEPARATE_USERS:-}" = true ] || SEPARATE_USERS=false
# The portal's branding, from the BRAND_* settings. All empty: daph's own look.
# Files (logo, favicon, font) are in ./brand, served as brand/<file>.
json() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }
BRAND_KEYS=""
add() { [ -n "$2" ] && BRAND_KEYS="${BRAND_KEYS:+$BRAND_KEYS, }\"$1\": $3"; return 0; }
add preset "${BRAND_PRESET:-}" "$(json "${BRAND_PRESET:-}")"
add name "${BRAND_NAME:-}" "$(json "${BRAND_NAME:-}")"
add logo "${BRAND_LOGO:-}" "$(json "brand/${BRAND_LOGO:-}")"
add logoDark "${BRAND_LOGO_DARK:-}" "$(json "brand/${BRAND_LOGO_DARK:-}")"
add favicon "${BRAND_FAVICON:-}" "$(json "brand/${BRAND_FAVICON:-}")"
add accent "${BRAND_ACCENT:-}" "$(json "${BRAND_ACCENT:-}")"
add accentDark "${BRAND_ACCENT_DARK:-}" "$(json "${BRAND_ACCENT_DARK:-}")"
if [ -n "${BRAND_FONT_FAMILY:-}" ]; then
  FONT="\"family\": $(json "$BRAND_FONT_FAMILY")"
  [ -n "${BRAND_FONT_CSS:-}" ] && FONT="$FONT, \"css\": $(json "$BRAND_FONT_CSS")"
  [ -n "${BRAND_FONT_FILE:-}" ] && FONT="$FONT, \"src\": $(json "brand/$BRAND_FONT_FILE")"
  add font x "{ $FONT }"
fi
BRAND_ENTRY=""
if [ -n "$BRAND_KEYS" ]; then
  BRAND_ENTRY=",
  \"brand\": { $BRAND_KEYS }"
fi

# Written to /tmp: nginx runs as a non-root user with a read-only root file system; nginx.conf serves it.
cat > /tmp/daph-config.json <<EOF
{
  "apiUrl": "${API_URL}",
  "assistUrl": "${ASSIST_URL}",
  "authApiUrl": "${AUTH_URL}",
  "crudUrl": "${CRUD_URL}",
  "incidentsUrl": "${INCIDENTS_URL}",
  "separateUsers": ${SEPARATE_USERS},
  "auth": {
    "authority": "${KEYCLOAK_AUTHORITY}",
    "clientId": "${KEYCLOAK_CLIENT_ID}"
  }${BRAND_ENTRY}
}
EOF

# The Content-Security-Policy: scripts only from the portal itself plus the hashed inline scripts of index.html;
# connections only to the portal, fbmcp-c, fbmcp-a, Keycloak, fbmcp-assist and fbmcp-crud; frames only from Keycloak (keycloak-js) and,
# where houses are sold on platforms, from Channex (its page to link an account);
# never shown in a frame. Angular sets inline styles, so style-src allows them.
origin() { printf '%s' "$1" | sed -E 's#^([A-Za-z][A-Za-z0-9+.-]*://[^/?]+).*#\1#'; }
KC_ORIGIN="$(origin "$KEYCLOAK_AUTHORITY")"
CONNECT="'self' $(origin "$API_URL") $KC_ORIGIN"
[ -n "$ASSIST_URL" ] && CONNECT="$CONNECT $(origin "$ASSIST_URL")"
[ -n "$AUTH_URL" ] && CONNECT="$CONNECT $(origin "$AUTH_URL")"
[ -n "$CRUD_URL" ] && CONNECT="$CONNECT $(origin "$CRUD_URL")"
FRAME="$KC_ORIGIN"
[ -n "${CHANNEX_URL:-}" ] && FRAME="$FRAME $(origin "$CHANNEX_URL")"
[ -n "$INCIDENTS_URL" ] && CONNECT="$CONNECT $(origin "$INCIDENTS_URL")"
STYLE="'self' 'unsafe-inline'"
FONT="'self' data:"
if [ -n "${BRAND_FONT_CSS:-}" ]; then
  # An external font stylesheet (Google Fonts, for example) loads its font files from another host.
  STYLE="$STYLE $(origin "$BRAND_FONT_CSS")"
  FONT="$FONT https:"
fi
SCRIPT_HASHES="$(cat /etc/nginx/csp-script-hashes 2>/dev/null || true)"
CSP="default-src 'self'; script-src 'self' $SCRIPT_HASHES; style-src $STYLE; font-src $FONT; img-src 'self' data: blob:; connect-src $CONNECT; frame-src $FRAME; form-action 'self' $KC_ORIGIN; frame-ancestors 'none'; base-uri 'self'; object-src 'none'"
cat > /tmp/daph-security-headers.conf <<HEADERS
add_header Content-Security-Policy "$CSP" always;
add_header X-Content-Type-Options "nosniff" always;
add_header Referrer-Policy "strict-origin-when-cross-origin" always;
add_header X-Frame-Options "DENY" always;
HEADERS

exec nginx -g 'daemon off;'
