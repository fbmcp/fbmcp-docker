#!/usr/bin/env bash
# Rebuild and recreate the auth deployment: Keycloak, its PostgreSQL and fbmcp-a (docker-compose.auth.yml).
# It is independent of the app stacks; each of them reaches it through KEYCLOAK_URL and FBMCP_AUTH_URL.
#
# Build the images from source with --build, or run a release's images by setting FBMCP_VERSION in its .env.
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

[ -f "$FBMCP_AUTH_COMPOSE" ] || die "auth compose not found: $FBMCP_AUTH_COMPOSE"

log "auth deployment from $FBMCP_AUTH_COMPOSE"
docker compose -p fbmcp-auth --project-directory "$FBMCP_COMPOSE_DIR" -f "$FBMCP_AUTH_COMPOSE" up -d --build "$@"
