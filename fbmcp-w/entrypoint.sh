#!/usr/bin/env bash
# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Writes /data/fbmcp.json and runs `fbmcp serve` with the agent token in FBMCP_API_TOKEN. An admin creates the agent
# and its token in the portal (Agents). Without a token the agent stays off.
set -euo pipefail

INSTANCE_ID="${FBMCP_INSTANCE_ID:-docker-agent-01}"
API_URL="${FBMCP_API_URL:-http://127.0.0.1:5080}"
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
  echo "The bundled agent is off: FBMCP_API_TOKEN is empty. To run it, create the agent '${INSTANCE_ID}' and a"
  echo "token in the portal (Agents) and set FBMCP_API_TOKEN in .env."
  exit 0
fi
export FBMCP_API_TOKEN

WORKFLOWS_CSV="${FBMCP_WORKFLOWS:-}"
jq \
  --arg id "$INSTANCE_ID" \
  --arg url "$API_URL" \
  --arg wfs "$WORKFLOWS_CSV" \
  --arg api "${FBMCP_API_HOSTS:-}" \
  --arg http "${FBMCP_HTTP_API_HOSTS:-}" \
  --arg db "${FBMCP_DB_HOSTS:-}" \
  --arg env "${FBMCP_ALLOWED_ENV:-}" \
  --arg plugs "${FBMCP_PLUGS:-}" \
  --slurpfile known /opt/fbmcp/plugs.json \
  'def csv: split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(length > 0));
   .instanceId = $id | .remote.baseUrl = $url | .license.dir = "/licenses" | .remote.workflows = ($wfs | csv)
   | .runtime.allowedApiHosts = (($api + "," + $http) | csv | unique) | .runtime.allowedHttpApiHosts = ($http | csv)
   | .runtime.allowedConnections = ($db | csv) | .runtime.allowedEnv = ($env | csv)
   | .runtime.plugs = ($plugs | csv | unique | map(. as $name | ($known[0][] | select(.name == $name))
       // error("FBMCP_PLUGS names an unknown plug: \($name)")))' \
  /opt/fbmcp/fbmcp.template.json > "$CONFIG_FILE"

echo "Validating config and starting fbmcp serve (${INSTANCE_ID}) ..."
/opt/fbmcp/fbmcp version
/opt/fbmcp/fbmcp validate --config "$CONFIG_FILE"
exec /opt/fbmcp/fbmcp serve --config "$CONFIG_FILE"
