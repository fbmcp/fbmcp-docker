#!/bin/bash
# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Applies the realm settings to the running Keycloak. Run by the keycloak-sync service after Keycloak is healthy,
# on every `docker compose up`.
#
# Keycloak imports fbmcp-realm.json only when the realm does not exist yet, so later changes would otherwise never
# reach it. This sets exactly these, and nothing else (users, roles and other changes made in the admin console
# stay as they are):
#   - the security settings of the realm: TLS for external clients, brute-force protection, the password policy,
#     session and token lifetimes, login and admin events, and a one-time password for every user;
#   - the redirect URIs and web origins of the client fbmcp-portal, from DAPH_URL;
#   - no password grant (ROPC) on the public clients fbmcp-portal and fbmcp-mcp-client;
#   - the secrets of the clients fbmcp-mcp, fbmcp-admin and fbmcp-assist, from FBMCP_*_CLIENT_SECRET;
#   - the optional client scope fbmcp-admin of fbmcp-mcp-client (the fbmcp-admin audience and the fbmcp-c roles).
#   - the master realm's frontend URL, http://localhost:KEYCLOAK_PORT, so the admin console signs in on the host's
#     port and never through the proxy (which blocks /admin and the master realm).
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

kc() { "$KCADM" "$@" --config "$CONFIG"; }

# A JSON string literal.
json() {
  local s="${1//\\/\\\\}"
  printf '"%s"' "${s//\"/\\\"}"
}

# The id from "id,name" lines on stdin whose name is $1 (the Keycloak image has no awk).
id_named() {
  local id name
  while IFS=, read -r id name; do
    if [ "$name" = "$1" ]; then printf '%s\n' "$id"; fi
  done
}

client_id() {
  kc get clients -r "$REALM" -q clientId="$1" --fields id --format csv --noquotes
}

required_client_id() {
  local id
  id="$(client_id "$1")"
  if [ -z "$id" ]; then
    echo "keycloak-sync: the client $1 is missing from the realm $REALM." >&2
    exit 1
  fi
  printf '%s' "$id"
}

# ---- realm security settings
POLICY="length(12) and notUsername and notEmail and passwordHistory(5)"
kc update "realms/$REALM" \
  -s sslRequired=external \
  -s bruteForceProtected=true -s permanentLockout=false -s failureFactor=5 \
  -s waitIncrementSeconds=60 -s maxFailureWaitSeconds=900 -s maxDeltaTimeSeconds=43200 \
  -s quickLoginCheckMilliSeconds=1000 -s minimumQuickLoginWaitSeconds=60 \
  -s "passwordPolicy=$POLICY" \
  -s accessTokenLifespan=300 -s ssoSessionIdleTimeout=1800 -s ssoSessionMaxLifespan=36000 \
  -s offlineSessionIdleTimeout=86400 -s offlineSessionMaxLifespanEnabled=true -s offlineSessionMaxLifespan=604800 \
  -s revokeRefreshToken=true -s refreshTokenMaxReuse=0 \
  -s eventsEnabled=true -s eventsExpiration=7776000 -s adminEventsEnabled=true -s adminEventsDetailsEnabled=false
# Every new user sets up a one-time password at the first sign-in. Users with one are asked for it at every sign-in
# by Keycloak's standard browser flow.
kc update "authentication/required-actions/CONFIGURE_TOTP" -r "$REALM" -s enabled=true -s defaultAction=true
echo "keycloak-sync: realm security settings applied"

# ---- clients
portal="$(required_client_id fbmcp-portal)"
kc update "clients/$portal" -r "$REALM" \
  -s "redirectUris=[$(json "$DAPH_URL/*")]" \
  -s "webOrigins=[$(json "$DAPH_URL")]" \
  -s directAccessGrantsEnabled=false
echo "keycloak-sync: fbmcp-portal accepts $DAPH_URL"

kc update "clients/$(required_client_id fbmcp-mcp-client)" -r "$REALM" -s directAccessGrantsEnabled=false

for pair in "fbmcp-mcp:$FBMCP_MCP_CLIENT_SECRET" "fbmcp-admin:$FBMCP_ADMIN_CLIENT_SECRET" \
  "fbmcp-assist:$FBMCP_ASSIST_CLIENT_SECRET"; do
  client="${pair%%:*}"
  kc update "clients/$(required_client_id "$client")" -r "$REALM" -s "secret=$(json "${pair#*:}")"
  echo "keycloak-sync: $client secret set from .env"
done

# ---- the optional scope fbmcp-admin: a token for fbmcp-admin only when the MCP client asks for it, with the user's
# fbmcp-c roles in it (fbmcp-admin lets in operators and admins only).
admin_scope="$(kc get client-scopes -r "$REALM" --fields id,name --format csv --noquotes | id_named fbmcp-admin)"
if [ -z "$admin_scope" ]; then
  kc create client-scopes -r "$REALM" -f - <<'JSON'
{
  "name": "fbmcp-admin",
  "description": "Access to the fbmcp-admin MCP server",
  "protocol": "openid-connect",
  "attributes": { "include.in.token.scope": "true", "display.on.consent.screen": "false" },
  "protocolMappers": [
    {
      "name": "fbmcp-admin-audience",
      "protocol": "openid-connect",
      "protocolMapper": "oidc-audience-mapper",
      "config": { "included.client.audience": "fbmcp-admin", "id.token.claim": "false", "access.token.claim": "true" }
    }
  ]
}
JSON
  admin_scope="$(kc get client-scopes -r "$REALM" --fields id,name --format csv --noquotes | id_named fbmcp-admin)"
  fbmcpc="$(required_client_id fbmcp-c)"
  kc get "clients/$fbmcpc/roles" -r "$REALM" | kc create "client-scopes/$admin_scope/scope-mappings/clients/$fbmcpc" -r "$REALM" -f -
  echo "keycloak-sync: created the client scope fbmcp-admin"
fi
mcp_client="$(required_client_id fbmcp-mcp-client)"
kc update "clients/$mcp_client/optional-client-scopes/$admin_scope" -r "$REALM"

# ---- the admin console: sign-in to the master realm on the host's port, not on KEYCLOAK_URL behind the proxy.
kc update realms/master -s "attributes.frontendUrl=$(json "http://localhost:${KEYCLOAK_PORT:-8080}")"
echo "keycloak-sync: admin console on http://localhost:${KEYCLOAK_PORT:-8080}/admin"
