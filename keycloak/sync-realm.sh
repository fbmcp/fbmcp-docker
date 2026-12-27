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
#   - the client fbmcp-crud and the fbmcp-crud audience on fbmcp-portal's tokens (the fbmcp-crud APIs);
#   - the fbmcp-a client, its secret, its fbmcp roles, and the users' role assignments copied from fbmcp-c to it
#     (roles moved to fbmcp-a when the Keycloak integration was split out of fbmcp-c);
#   - the optional client scope fbmcp-admin of fbmcp-mcp-client (the fbmcp-admin audience and the fbmcp-a roles).
#   - the master realm's frontend URL (KEYCLOAK_ADMIN_URL, default http://localhost:KEYCLOAK_PORT), so the admin
#     console signs in directly and never through the proxy (which blocks /admin and the master realm).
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
# Every portal that signs in through this client: DAPH_URL plus each URL in PORTAL_URLS (comma-separated).
# Each stack has its own portal host, so the list must include all of them. Without it, a sign-in from
# another stack fails with "Invalid parameter: redirect_uri".
portal_urls="$DAPH_URL"
if [ -n "${PORTAL_URLS:-}" ]; then
  portal_urls="$portal_urls,$PORTAL_URLS"
fi
redirects=""
origins=""
IFS=',' read -r -a portal_list <<< "$portal_urls"
for url in "${portal_list[@]}"; do
  url="${url// /}"
  [ -n "$url" ] || continue
  redirects="${redirects:+$redirects,}$(json "$url/*")"
  origins="${origins:+$origins,}$(json "$url")"
done

portal="$(required_client_id fbmcp-portal)"
kc update "clients/$portal" -r "$REALM" \
  -s "redirectUris=[$redirects]" \
  -s "webOrigins=[$origins]" \
  -s directAccessGrantsEnabled=false
echo "keycloak-sync: fbmcp-portal accepts $portal_urls"

kc update "clients/$(required_client_id fbmcp-mcp-client)" -r "$REALM" -s directAccessGrantsEnabled=false

# The fbmcp-crud APIs (a user's own houses): a bearer-only client for their audience, and that audience on the
# portal's tokens, so daph's token is good for them too. Added when missing; running this again changes nothing.
if [ -z "$(client_id fbmcp-crud)" ]; then
  kc create clients -r "$REALM" -f - >/dev/null <<'JSON'
{
  "clientId": "fbmcp-crud",
  "name": "fbmcp-crud APIs",
  "enabled": true,
  "protocol": "openid-connect",
  "publicClient": false,
  "bearerOnly": true,
  "standardFlowEnabled": false,
  "directAccessGrantsEnabled": false
}
JSON
  echo "keycloak-sync: created the client fbmcp-crud"
fi
if ! kc get "clients/$portal/protocol-mappers/models" -r "$REALM" --fields name --format csv --noquotes | grep -xF fbmcp-crud-audience >/dev/null; then
  kc create "clients/$portal/protocol-mappers/models" -r "$REALM" -f - >/dev/null <<'JSON'
{
  "name": "fbmcp-crud-audience",
  "protocol": "openid-connect",
  "protocolMapper": "oidc-audience-mapper",
  "config": { "included.client.audience": "fbmcp-crud", "id.token.claim": "false", "access.token.claim": "true" }
}
JSON
  echo "keycloak-sync: the portal's tokens carry the audience fbmcp-crud"
fi

# ---- fbmcp-a: the client that owns the fbmcp roles and reads users with its service account.
auth_client="$(client_id fbmcp-a)"
if [ -z "$auth_client" ]; then
  kc create clients -r "$REALM" -f - <<JSON
{
  "clientId": "fbmcp-a",
  "name": "fbmcp-a auth",
  "enabled": true,
  "protocol": "openid-connect",
  "publicClient": false,
  "clientAuthenticatorType": "client-secret",
  "secret": $(json "$FBMCP_AUTH_CLIENT_SECRET"),
  "standardFlowEnabled": false,
  "implicitFlowEnabled": false,
  "directAccessGrantsEnabled": false,
  "serviceAccountsEnabled": true
}
JSON
  auth_client="$(required_client_id fbmcp-a)"
  echo "keycloak-sync: created the client fbmcp-a"
fi
kc update "clients/$auth_client" -r "$REALM" -s "secret=$(json "$FBMCP_AUTH_CLIENT_SECRET")" -s serviceAccountsEnabled=true
echo "keycloak-sync: fbmcp-a secret set from .env"
# Standard token exchange (RFC 8693): fbmcp-a exchanges a user's token for the audience of each service. Keycloak
# refuses the exchange ("Standard token exchange is not enabled for the requested client") unless this is on.
kc update "clients/$auth_client" -r "$REALM" -f - <<'JSON'
{"attributes": {"standard.token.exchange.enabled": "true"}}
JSON
echo "keycloak-sync: fbmcp-a may exchange tokens (standard token exchange)"
# The audiences fbmcp-a may exchange for: Keycloak refuses "Requested audience not available" unless the requesting
# client's own audience mappers offer it. fbmcp-query (fbmcp-mcp), fbmcp-c, fbmcp-assist and fbmcp-crud (for the
# real-estate domain's fbmcp-houses-mcp) are the ones asked for, each together with fbmcp-a itself: an exchanged token
# keeps only the roles of the clients it was asked for, and the fbmcp roles are fbmcp-a's.
existing_mappers="$(kc get "clients/$auth_client/protocol-mappers/models" -r "$REALM" --fields name --format csv --noquotes)"
for aud in fbmcp-mcp fbmcp-c fbmcp-assist fbmcp-crud fbmcp-a; do
  name="$aud-audience"
  if grep -qxF "$name" <<< "$existing_mappers"; then
    continue
  fi
  kc create "clients/$auth_client/protocol-mappers/models" -r "$REALM" -f - >/dev/null <<JSON
{
  "name": "$name",
  "protocol": "openid-connect",
  "protocolMapper": "oidc-audience-mapper",
  "config": { "included.client.audience": "$aud", "id.token.claim": "false", "access.token.claim": "true" }
}
JSON
  echo "keycloak-sync: fbmcp-a may exchange for the audience $aud"
done

role_id() { kc get "clients/$1/roles/$2" -r "$REALM" --fields id --format csv --noquotes 2>/dev/null; }

for role in viewer operator admin; do
  if [ -z "$(role_id "$auth_client" "$role")" ]; then
    case "$role" in
      viewer)   desc="Read-only access to portal data" ;;
      operator) desc="Start/cancel runs and manage workflows" ;;
      admin)    desc="Manage agents, tokens, audit chains, users and roles" ;;
    esac
    kc create "clients/$auth_client/roles" -r "$REALM" -s "name=$role" -s "description=$desc" >/dev/null
    echo "keycloak-sync: created the role $role on fbmcp-a"
  fi
done

# fbmcp-a reads users (and gives roles) with its service account.
sa="$(kc get "clients/$auth_client/service-account-user" -r "$REALM" --fields id --format csv --noquotes)"
rm_client="$(required_client_id realm-management)"
vu="$(role_id "$rm_client" view-users)"
mu="$(role_id "$rm_client" manage-users)"
if [ -n "$sa" ] && [ -n "$vu" ] && [ -n "$mu" ]; then
  kc create "users/$sa/role-mappings/clients/$rm_client" -r "$REALM" -f - >/dev/null <<JSON
[{"id":"$vu","name":"view-users"},{"id":"$mu","name":"manage-users"}]
JSON
  echo "keycloak-sync: fbmcp-a may read users and their roles"
fi

# Users' roles moved from the fbmcp-c client to fbmcp-a. Copy the assignments; running this again changes nothing.
fbmcpc="$(required_client_id fbmcp-c)"
for uid in $(kc get users -r "$REALM" -q max=2000 --fields id --format csv --noquotes 2>/dev/null); do
  names="$(kc get "users/$uid/role-mappings/clients/$fbmcpc" -r "$REALM" 2>/dev/null | grep -o '"name" *: *"[a-z]*"' | sed 's/.*"\([a-z]*\)"$/\1/' || true)"
  payload=""
  for name in $names; do
    # shellcheck disable=SC2194 # the fixed list is searched for the name
    case " viewer operator admin " in
      *" $name "*) ;;
      *) continue ;;
    esac
    id="$(role_id "$auth_client" "$name")"
    [ -n "$id" ] && payload="$payload${payload:+,}{\"id\":\"$id\",\"name\":\"$name\"}"
  done
  if [ -n "$payload" ]; then
    printf '[%s]' "$payload" | kc create "users/$uid/role-mappings/clients/$auth_client" -r "$REALM" -f - >/dev/null 2>&1 || true
  fi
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
  kc get "clients/$auth_client/roles" -r "$REALM" | kc create "client-scopes/$admin_scope/scope-mappings/clients/$auth_client" -r "$REALM" -f -
  echo "keycloak-sync: created the client scope fbmcp-admin"
fi
mcp_client="$(required_client_id fbmcp-mcp-client)"
kc update "clients/$mcp_client/optional-client-scopes/$admin_scope" -r "$REALM"
# The MCP clients' tokens carry the user's fbmcp-a roles, which the exchanged tokens keep.
kc update "clients/$mcp_client" -r "$REALM" -s fullScopeAllowed=true
# An existing scope keeps its old mapping; add fbmcp-a's roles to it too.
kc get "clients/$auth_client/roles" -r "$REALM" | kc create "client-scopes/$admin_scope/scope-mappings/clients/$auth_client" -r "$REALM" -f - >/dev/null 2>&1 || true

# ---- optional headless service-account client (client_credentials grant for M2M / CI / MCP / automated triage).
# Created or updated only when FBMCP_HEADLESS_CLIENT_SECRET is set.
if [ -n "${FBMCP_HEADLESS_CLIENT_SECRET:-}" ]; then
  headless_client="$(client_id fbmcp-headless)"
  if [ -z "$headless_client" ]; then
    kc create clients -r "$REALM" -f - >/dev/null <<JSON
{
  "clientId": "fbmcp-headless",
  "name": "fbmcp headless service account",
  "description": "Confidential client using client_credentials for headless monitoring APIs, MCP and CI/CD.",
  "enabled": true,
  "protocol": "openid-connect",
  "publicClient": false,
  "clientAuthenticatorType": "client-secret",
  "secret": $(json "$FBMCP_HEADLESS_CLIENT_SECRET"),
  "standardFlowEnabled": false,
  "implicitFlowEnabled": false,
  "directAccessGrantsEnabled": false,
  "serviceAccountsEnabled": true,
  "protocolMappers": [
    {
      "name": "fbmcp-c-audience",
      "protocol": "openid-connect",
      "protocolMapper": "oidc-audience-mapper",
      "consentRequired": false,
      "config": { "included.client.audience": "fbmcp-c", "id.token.claim": "false", "access.token.claim": "true" }
    },
    {
      "name": "fbmcp-crud-audience",
      "protocol": "openid-connect",
      "protocolMapper": "oidc-audience-mapper",
      "consentRequired": false,
      "config": { "included.client.audience": "fbmcp-crud", "id.token.claim": "false", "access.token.claim": "true" }
    },
    {
      "name": "fbmcp-mcp-audience",
      "protocol": "openid-connect",
      "protocolMapper": "oidc-audience-mapper",
      "consentRequired": false,
      "config": { "included.client.audience": "fbmcp-mcp", "id.token.claim": "false", "access.token.claim": "true" }
    },
    {
      "name": "fbmcp-admin-audience",
      "protocol": "openid-connect",
      "protocolMapper": "oidc-audience-mapper",
      "consentRequired": false,
      "config": { "included.client.audience": "fbmcp-admin", "id.token.claim": "false", "access.token.claim": "true" }
    }
  ]
}
JSON
    headless_client="$(required_client_id fbmcp-headless)"
    echo "keycloak-sync: created client fbmcp-headless"
  else
    kc update "clients/$headless_client" -r "$REALM" \
      -s "secret=$(json "$FBMCP_HEADLESS_CLIENT_SECRET")" \
      -s serviceAccountsEnabled=true -s standardFlowEnabled=false -s directAccessGrantsEnabled=false
  fi

  headless_role="${FBMCP_HEADLESS_ROLE:-operator}"
  headless_sa="$(kc get "clients/$headless_client/service-account-user" -r "$REALM" --fields id --format csv --noquotes)"
  headless_rid="$(role_id "$auth_client" "$headless_role")"
  if [ -n "$headless_sa" ] && [ -n "$headless_rid" ]; then
    kc create "users/$headless_sa/role-mappings/clients/$auth_client" -r "$REALM" -f - >/dev/null 2>&1 <<JSON || true
[{"id":"$headless_rid","name":"$headless_role"}]
JSON
    echo "keycloak-sync: fbmcp-headless service account has role $headless_role"
  fi
fi

# ---- the admin console: sign-in to the master realm on the host's port, not on KEYCLOAK_URL behind the proxy.
admin_url="${KEYCLOAK_ADMIN_URL:-http://localhost:${KEYCLOAK_PORT:-8080}}"
kc update realms/master -s "attributes.frontendUrl=$(json "$admin_url")"
echo "keycloak-sync: admin console on $admin_url/admin"
