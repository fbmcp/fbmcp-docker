#!/bin/sh
# Copyright (c) 2026 Ioannis Brant-Ioannidis
# SPDX-License-Identifier: MIT
#
# Run by the auth deployment's preflight service before anything else starts (docker-compose.auth.yml). It refuses
# default or short secrets and non-https public URLs. Nothing is changed; the messages say what to set.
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
secret KEYCLOAK_DB_PASSWORD "${KEYCLOAK_DB_PASSWORD:-}" keycloak 16
secret KEYCLOAK_ADMIN_PASSWORD "${KEYCLOAK_ADMIN_PASSWORD:-}" admin 16
secret FBMCP_AUTH_CLIENT_SECRET "${FBMCP_AUTH_CLIENT_SECRET:-}" fbmcp-a-dev-secret-change-me 32
secret FBMCP_AUTH_SERVICE_SECRET "${FBMCP_AUTH_SERVICE_SECRET:-}" fbmcp-auth-dev-secret-change-me 32

for pair in "DAPH_URL=${DAPH_URL:-}" "KEYCLOAK_URL=${KEYCLOAK_URL:-}" "FBMCP_AUTH_URL=${FBMCP_AUTH_URL:-}"; do
  case "${pair#*=}" in
    https://*) ;;
    *) fail "${pair%%=*} must be an https:// address served by the app stack's proxy." ;;
  esac
done
[ "${KEYCLOAK_PROXY_HEADERS:-}" = "xforwarded" ] ||
  fail "KEYCLOAK_PROXY_HEADERS must be xforwarded behind the app stack's proxy."

if [ "$failed" -ne 0 ]; then
  echo "preflight: the auth deployment was not started." >&2
  exit 1
fi
echo "preflight: OK"
