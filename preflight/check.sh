#!/bin/sh
# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Run by the preflight service before anything else starts. The stack refuses to start while a secret still has its
# published default or is too short, or a public URL is not https (the reverse proxy is the only way in).
# Nothing is changed; the messages say what to set in .env.
set -eu

failed=0
fail() { echo "preflight: $1" >&2; failed=1; }

# name, value, default, minimum length
secret() {
  if [ "$2" = "$3" ] || printf '%s' "$2" | grep -q 'change-me'; then
    fail "$1 still has its default value. Set a new random value in .env (openssl rand -hex 32)."
  elif [ "${#2}" -lt "$4" ]; then
    fail "$1 is shorter than $4 characters."
  fi
}
secret POSTGRES_PASSWORD "${POSTGRES_PASSWORD:-}" fbmcpc 16
secret FBMCP_AUTH_SERVICE_SECRET "${FBMCP_AUTH_SERVICE_SECRET:-}" fbmcp-auth-dev-secret-change-me 32
secret FBMCP_REPORT_SECRET "${FBMCP_REPORT_SECRET:-}" fbmcp-report-dev-secret-change-me 32
secret FBMCP_ML_SECRET "${FBMCP_ML_SECRET:-}" fbmcp-ml-dev-secret-change-me 32
secret FBMCPC_DB_PASSWORD "${FBMCPC_DB_PASSWORD:-}" fbmcpc_app 16
secret FBMCP_CRUD_DB_PASSWORD "${FBMCP_CRUD_DB_PASSWORD:-}" fbmcp_crud_app 16
secret FBMCP_AUDIT_KEY "${FBMCP_AUDIT_KEY:-}" "" 32

for pair in "DAPH_URL=${DAPH_URL:-}" "KEYCLOAK_URL=${KEYCLOAK_URL:-}" "FBMCP_AUTH_URL=${FBMCP_AUTH_URL:-}" \
  "FBMCPC_URL=${FBMCPC_URL:-}" "FBMCP_QUERY_URL=${FBMCP_QUERY_URL:-}" \
  "FBMCP_ASSIST_URL=${FBMCP_ASSIST_URL:-}" "FBMCP_HOUSES_URL=${FBMCP_HOUSES_URL:-}"; do
  case "${pair#*=}" in
    https://*) ;;
    *) fail "${pair%%=*} must be an https:// address served by the reverse proxy (--profile proxy)." ;;
  esac
done
# The real-estate cloud has no fbmcp-admin, and always has the houses (docker-compose.real-estate.yml).
if [ "${FBMCP_AREA:-}" = real-estate ]; then
  [ -n "${FBMCP_CRUD_URL:-}" ] || fail "FBMCP_CRUD_URL must be set: the real-estate portal is for the user's own houses."
else
  case "${FBMCP_ADMIN_URL:-}" in
    https://*) ;;
    *) fail "FBMCP_ADMIN_URL must be an https:// address served by the reverse proxy (--profile proxy)." ;;
  esac
fi
# Only a portal for the user's own houses has it.
if [ -n "${FBMCP_CRUD_URL:-}" ]; then
  case "${FBMCP_CRUD_URL}" in
    https://*) ;;
    *) fail "FBMCP_CRUD_URL must be an https:// address served by the reverse proxy (--profile proxy)." ;;
  esac
fi
if [ -n "${FBMCP_INCIDENTS_URL:-}" ]; then
  case "${FBMCP_INCIDENTS_URL}" in
    https://*) ;;
    *) fail "FBMCP_INCIDENTS_URL must be an https:// address served by the reverse proxy (--profile proxy)." ;;
  esac
fi
if [ "$failed" -ne 0 ]; then
  echo "preflight: the stack was not started." >&2
  exit 1
fi
echo "preflight: OK"
