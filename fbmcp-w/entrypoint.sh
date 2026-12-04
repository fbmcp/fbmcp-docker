#!/usr/bin/env bash
# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Bootstraps the fbmcp-w agent against fbmcp-c (if no FBMCP_API_TOKEN is given),
# writes /data/fbmcp.json, and runs `fbmcp serve`.
set -euo pipefail

INSTANCE_ID="${FBMCP_INSTANCE_ID:-docker-agent-01}"
API_URL="${FBMCP_API_URL:-http://127.0.0.1:5080}"
TOKEN_FILE="/data/agent.token"
CONFIG_FILE="/data/fbmcp.json"

mkdir -p /data/work /data/workflows /data/audit /data/backup /data/input

echo "Waiting for fbmcp-c at ${API_URL}/health/ready ..."
for _ in $(seq 1 60); do
  if curl -fsS "${API_URL}/health/ready" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
curl -fsS "${API_URL}/health/ready" >/dev/null

if [ -z "${FBMCP_API_TOKEN:-}" ]; then
  if [ -f "$TOKEN_FILE" ]; then
    FBMCP_API_TOKEN="$(cat "$TOKEN_FILE")"
  else
    echo "Bootstrapping agent '${INSTANCE_ID}' via Keycloak and fbmcp-c ..."
    KC_TOKEN_URL="${KEYCLOAK_TOKEN_URL:-http://keycloak:8080/realms/fbmcp/protocol/openid-connect/token}"
    KC_USER="${KEYCLOAK_BOOTSTRAP_USER:-admin}"
    KC_PASS="${KEYCLOAK_BOOTSTRAP_PASSWORD:-admin}"

    ADMIN_JWT=""
    for _ in $(seq 1 30); do
      ADMIN_JWT="$(curl -fsS -X POST "$KC_TOKEN_URL" \
        -H "Content-Type: application/x-www-form-urlencoded" \
        -d "grant_type=password" \
        -d "client_id=fbmcp-portal" \
        -d "username=${KC_USER}" \
        -d "password=${KC_PASS}" 2>/dev/null | jq -r '.access_token // empty' || true)"
      [ -n "$ADMIN_JWT" ] && break
      sleep 2
    done
    if [ -z "$ADMIN_JWT" ]; then
      echo "error: could not obtain admin JWT from ${KC_TOKEN_URL}" >&2
      exit 1
    fi

    # Create the agent (409 Conflict means it already exists from a previous run).
    status="$(curl -sS -o /dev/null -w '%{http_code}' -X POST "${API_URL}/api/v1/agents" \
      -H "Authorization: Bearer ${ADMIN_JWT}" \
      -H "Content-Type: application/json" \
      -d "{\"id\":\"${INSTANCE_ID}\",\"displayName\":\"Docker Agent (${INSTANCE_ID})\"}")"
    if [ "$status" != "201" ] && [ "$status" != "409" ]; then
      echo "error: POST /api/v1/agents returned HTTP $status" >&2
      exit 1
    fi

    # Issue a credential for the agent.
    FBMCP_API_TOKEN="$(curl -fsS -X POST "${API_URL}/api/v1/agents/${INSTANCE_ID}/credentials" \
      -H "Authorization: Bearer ${ADMIN_JWT}" \
      -H "Content-Type: application/json" \
      -d "{\"name\":\"docker-bootstrap\"}" | jq -r '.token')"
    if [ -z "$FBMCP_API_TOKEN" ] || [ "$FBMCP_API_TOKEN" = "null" ]; then
      echo "error: failed to create agent credential" >&2
      exit 1
    fi

    umask 077
    printf '%s' "$FBMCP_API_TOKEN" > "$TOKEN_FILE"
  fi
fi
export FBMCP_API_TOKEN

WORKFLOWS_CSV="${FBMCP_WORKFLOWS:-}"
jq \
  --arg id "$INSTANCE_ID" \
  --arg url "$API_URL" \
  --arg wfs "$WORKFLOWS_CSV" \
  '.instanceId = $id | .remote.baseUrl = $url | .license.dir = "/licenses" | .remote.workflows = (if $wfs == "" then [] else ($wfs | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(length > 0))) end)' \
  /opt/fbmcp/fbmcp.template.json > "$CONFIG_FILE"

echo "Validating config and starting fbmcp serve (${INSTANCE_ID}) ..."
/opt/fbmcp/fbmcp version
/opt/fbmcp/fbmcp validate --config "$CONFIG_FILE"
exec /opt/fbmcp/fbmcp serve --config "$CONFIG_FILE"
