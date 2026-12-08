#!/bin/bash
# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Applies the realm settings that come from .env to the running Keycloak. Run by the keycloak-sync service after
# Keycloak is healthy, on every `docker compose up`.
#
# Keycloak imports fbmcp-realm.json only when the realm does not exist yet, so later changes to .env would otherwise
# never reach it. This sets exactly these, and nothing else (users, roles and other changes made in the admin console
# stay as they are):
#   - the redirect URIs and web origins of the client fbmcp-portal, from DAPH_URL;
#   - the secrets of the clients fbmcp-mcp, fbmcp-admin and fbmcp-assist, from FBMCP_*_CLIENT_SECRET.
set -euo pipefail

KCADM=/opt/keycloak/bin/kcadm.sh
CONFIG=/tmp/kcadm.config
REALM=fbmcp

if ! "$KCADM" config credentials --config "$CONFIG" --server http://keycloak:8080 --realm master \
  --user "$KEYCLOAK_ADMIN" --password "$KEYCLOAK_ADMIN_PASSWORD" >/dev/null; then
  echo "keycloak-sync: cannot sign in to Keycloak as '$KEYCLOAK_ADMIN'. If the admin password was changed in the" >&2
  echo "admin console, put the same password in KEYCLOAK_ADMIN_PASSWORD in .env. Nothing was changed." >&2
  exit 1
fi

# A JSON string literal.
json() {
  local s="${1//\\/\\\\}"
  printf '"%s"' "${s//\"/\\\"}"
}

client_id() {
  local id
  id="$("$KCADM" get clients --config "$CONFIG" -r "$REALM" -q clientId="$1" --fields id --format csv --noquotes)"
  if [ -z "$id" ]; then
    echo "keycloak-sync: the client $1 is missing from the realm $REALM." >&2
    exit 1
  fi
  printf '%s' "$id"
}

portal="$(client_id fbmcp-portal)"
"$KCADM" update "clients/$portal" --config "$CONFIG" -r "$REALM" \
  -s "redirectUris=[$(json "$DAPH_URL/*"),\"http://127.0.0.1:4200/*\"]" \
  -s "webOrigins=[$(json "$DAPH_URL"),\"http://127.0.0.1:4200\",\"+\"]"
echo "keycloak-sync: fbmcp-portal accepts $DAPH_URL"

for pair in "fbmcp-mcp:$FBMCP_MCP_CLIENT_SECRET" "fbmcp-admin:$FBMCP_ADMIN_CLIENT_SECRET" \
  "fbmcp-assist:$FBMCP_ASSIST_CLIENT_SECRET"; do
  client="${pair%%:*}"
  "$KCADM" update "clients/$(client_id "$client")" --config "$CONFIG" -r "$REALM" -s "secret=$(json "${pair#*:}")"
  echo "keycloak-sync: $client secret set from .env"
done
