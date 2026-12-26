#!/usr/bin/env bash
# Rebuild one module's image(s) from source, then recreate only those services in
# the stacks you name -- each stack independently. Keycloak and its database are
# never touched: only application containers are recreated, and the data volumes
# (pgdata, agent_data, and above all Keycloak's kcdata) are left in place.
#
# The daph integrity signing key and every license are picked up from fbmcp-l.
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] <module> [stack ...]

module   one of: $ALL_MODULES
stack    one of: $ALL_STACKS   (default: every stack)

Options:
  --no-build   skip the image rebuild; only sync licenses and recreate
  -n           dry run: print the commands without running them
  -h           show this help

Examples:
  $(basename "$0") daph                 rebuild daph, redeploy it everywhere
  $(basename "$0") fbmcp-c school hotels
  $(basename "$0") fbmp --no-build real-estate
  $(basename "$0") all real-estate      everything, the houses API and its MCP server included

A stack only gets the services it defines: fbmcp-crud-real-estate and fbmcp-houses-mcp
run in the real-estate stack, and fbmcp-crud-monitoring runs in the monitoring stack.
EOF
}

require_docker

NO_BUILD=0; DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --no-build) NO_BUILD=1 ;;
    -n) DRY=1 ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *) break ;;
  esac
  shift
done

[ $# -ge 1 ] || { usage; die "missing module"; }
MODULE=$1; shift
services=$(module_services "$MODULE") || die "unknown module '$MODULE' (one of: $ALL_MODULES)"

if [ $# -ge 1 ]; then STACKS=$*; else STACKS=$ALL_STACKS; fi
for s in $STACKS; do
  stack_dir "$s" >/dev/null 2>&1 || die "unknown stack '$s' (one of: $ALL_STACKS)"
  [ -d "$(stack_dir "$s")" ] || die "stack folder not found: $(stack_dir "$s")"
done

# --- 1. build the module's image(s), tagged with the stacks' FBMCP_VERSION ---
if [ "$NO_BUILD" -eq 0 ]; then
  [ -f "$FBMCP_COMPOSE_DIR/docker-compose.yml" ] \
    || die "compose with build contexts not found: $FBMCP_COMPOSE_DIR/docker-compose.yml"
  log "building [$services] (tag $FBMCP_TAG)"
  # daph's build signs its files with the integrity key (a compose build secret
  # read from the environment). Load it from fbmcp-l when not already set.
  if [ -z "${INTEGRITY_SIGNING_KEY:-}" ]; then
    [ -f "$FBMCP_INTEGRITY_KEY_FILE" ] || die "integrity key not found: $FBMCP_INTEGRITY_KEY_FILE"
    INTEGRITY_SIGNING_KEY=$(cat "$FBMCP_INTEGRITY_KEY_FILE")
    export INTEGRITY_SIGNING_KEY
  fi
  export INTEGRITY_KEY_ID="$FBMCP_INTEGRITY_KEY_ID"
  export FBMCP_VERSION="$FBMCP_TAG"
  export FBMCP_REGISTRY
  if [ "$DRY" -eq 1 ]; then
    echo "dry: (cd $FBMCP_COMPOSE_DIR && docker compose build $services)"
  else
    (cd "$FBMCP_COMPOSE_DIR" && docker compose build $services)
  fi
fi

# --- 2. make sure what every stack needs is up: Keycloak + fbmcp-a, and Caddy ---
if [ "$DRY" -eq 1 ]; then
  echo "dry: start the auth stack and the Caddy proxy if they are not running"
else
  ensure_auth
  ensure_proxy
fi

# The services to wait for after the recreate (the agent and one-shot jobs have
# no healthcheck worth waiting on).
wait_services="postgres fbmcp-c daph"
case "$MODULE" in
  all) wait_services="$wait_services fbmcp-query fbmcp-admin fbmcp-assist fbmcp-crud-real-estate fbmcp-crud-monitoring fbmcp-houses-mcp fbmcp-ml" ;;
  fbmcp-ai) wait_services="$wait_services fbmcp-query fbmcp-admin fbmcp-assist fbmcp-houses-mcp" ;;
  fbmcp-crud) wait_services="$wait_services fbmcp-crud-real-estate fbmcp-crud-monitoring" ;;
  fbmcp-ml) wait_services="$wait_services fbmcp-ml" ;;
esac

# only_defined <stack> <service...>: the services the stack's compose file defines.
only_defined() {
  local s=$1 defined svc out=""; shift
  defined=" $(stack_compose "$s" $(stack_profile "$s") config --services 2>/dev/null | tr '\n' ' ') "
  for svc in "$@"; do
    case "$defined" in *" $svc "*) out="$out $svc" ;; esac
  done
  printf '%s' "${out# }"
}

# --- 3. per stack: refresh licenses, then recreate only this module's services ---
failed=""
for s in $STACKS; do
  dir=$(stack_dir "$s")
  if [ "$DRY" -eq 1 ]; then
    echo "dry: $s -> sync licenses into $dir/licenses"
  else
    mkdir -p "$dir/licenses"
    for p in $LICENSE_PRODUCTS; do
      src=$(license_src "$p")
      if [ -f "$src" ]; then
        cp "$src" "$dir/licenses/$p.lic"
        chmod 600 "$dir/licenses/$p.lic"
      else
        warn "no license at $src (leaving $dir/licenses/$p.lic as is)"
      fi
    done
  fi
  if [ "$DRY" -eq 1 ]; then
    echo "dry: $s -> docker compose $(stack_profile "$s") up -d --pull never (start dependencies, recreate changed ones)"
    echo "dry: $s -> docker compose $(stack_profile "$s") up -d --pull never --no-deps $services"
    echo "dry: $s -> wait for [$wait_services], then check the portal and API through Caddy"
    continue
  fi
  ensure_report_secret "$s"
  ensure_ml_secret "$s"
  [ "$NO_BUILD" -eq 1 ] || save_version "$s" "$FBMCP_TAG"
  # --no-deps alone skips the databases and preflight the services wait on,
  # so bring up the whole stack first. This also recreates a container whose
  # compose config changed (a stale preflight kept old environment values).
  # The monitoring stack also starts Caddy (profile proxy).
  log "$s: starting dependencies (databases, preflight)"
  stack_compose "$s" $(stack_profile "$s") up -d --pull never
  stack_services=$(only_defined "$s" $services)
  stack_wait=$(only_defined "$s" $wait_services)
  if [ -z "$stack_services" ]; then
    log "$s: runs none of [$services]; nothing to recreate"
  else
    log "$s: recreating [$stack_services]"
    stack_compose "$s" $(stack_profile "$s") up -d --pull never --no-deps $stack_services
  fi
  fix_agent_network "$s"
  log "$s: waiting for [$stack_wait]"
  wait_healthy "$s" $stack_wait
  smoke_check "$s" || failed="$failed $s"
done

if [ "$DRY" -eq 1 ]; then
  log "dry run: nothing was changed"
elif [ -n "$failed" ]; then
  die "deployed, but not reachable through Caddy:$failed (see the warnings above)"
else
  log "done"
fi
