#!/bin/sh
set -eu

API_URL="${API_URL:-http://localhost:5080}"
KEYCLOAK_AUTHORITY="${KEYCLOAK_AUTHORITY:-http://localhost:8080/realms/fbmcp}"
KEYCLOAK_CLIENT_ID="${KEYCLOAK_CLIENT_ID:-fbmcp-portal}"
MOCK_MODE="${MOCK_MODE:-false}"
# Empty: no AI mode in the portal.
ASSIST_URL="${ASSIST_URL:-}"
# The portal's branding, from the BRAND_* settings (see README.md, Branding). All empty: daph's own look.
# Files (logo, favicon, font) are in ./brand, served as brand/<file>.
json() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }
BRAND_KEYS=""
add() { [ -n "$2" ] && BRAND_KEYS="${BRAND_KEYS:+$BRAND_KEYS, }\"$1\": $3"; return 0; }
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

cat > /usr/share/nginx/html/config.json <<EOF
{
  "apiUrl": "${API_URL}",
  "assistUrl": "${ASSIST_URL}",
  "mock": ${MOCK_MODE},
  "auth": {
    "authority": "${KEYCLOAK_AUTHORITY}",
    "clientId": "${KEYCLOAK_CLIENT_ID}"
  }${BRAND_ENTRY}
}
EOF

exec nginx -g 'daemon off;'
