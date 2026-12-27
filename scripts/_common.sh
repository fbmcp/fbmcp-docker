#!/usr/bin/env bash
# Shared configuration and helpers for the fbmcp-docker deploy scripts.
# Sourced by deploy-module.sh and reset-and-ingest.sh; do not run on its own.
#
# Every path is overridable through environment variables so the same scripts
# work for a different checkout layout or a different release folder.
#
# The scripts that include this file use the variables it sets.
# shellcheck disable=SC2034

# The build workspace: a folder whose entries are symlinks to every repository,
# sitting next to the fbmcp-docker checkout.
FBMCP_WORKSPACE="${FBMCP_WORKSPACE:-$HOME/Documents/GitHub/fbmcp-docker}"
# The fbmcp-docker checkout that holds the docker-compose.yml WITH build contexts.
FBMCP_COMPOSE_DIR="${FBMCP_COMPOSE_DIR:-$FBMCP_WORKSPACE/fbmcp-docker}"
# The auth deployment (Keycloak + fbmcp-a), separate from the app stacks: docker-compose.auth.yml.
FBMCP_AUTH_COMPOSE="${FBMCP_AUTH_COMPOSE:-$FBMCP_COMPOSE_DIR/docker-compose.auth.yml}"
# Where the five running stacks live (one folder per Compose project).
FBMCP_STACKS_ROOT="${FBMCP_STACKS_ROOT:-$HOME/fbmcp-deploy/4.0.0}"
# fbmcp-l: the integrity signing key and the per-product issued licenses.
FBMCP_L="${FBMCP_L:-$HOME/Documents/GitHub/fbmcp-l}"
# Workflow config sources.
FBMCP_WORKFLOWS="${FBMCP_WORKFLOWS:-$HOME/Documents/GitHub/fbmcp-workflows}"
# The hotel workflows and their data live with the other domains.
FBMCP_HOTEL_WORKFLOWS="${FBMCP_HOTEL_WORKFLOWS:-$FBMCP_WORKFLOWS/hotels}"
# Image tag the stacks run (their FBMCP_VERSION). Local images are tagged with it.
FBMCP_TAG="${FBMCP_TAG:-4.0.0-local}"
FBMCP_REGISTRY="${FBMCP_REGISTRY:-ghcr.io/fbmcp}"

# The integrity signing key (used only by daph's build) and its key id.
FBMCP_INTEGRITY_KEY_FILE="${FBMCP_INTEGRITY_KEY_FILE:-$FBMCP_L/integrity/keys/private/int-2026-01.key}"
FBMCP_INTEGRITY_KEY_ID="${FBMCP_INTEGRITY_KEY_ID:-int-2026-01}"

ALL_STACKS="monitoring hotels school financial real-estate"
ALL_MODULES="daph fbmcp-c fbmcp-w fbmcp-plugs fbme fbmp fbma fbmq fbmdr fbmcp-ai fbmcp-crud fbmcp-ml all"
LICENSE_PRODUCTS="daph fbmcp-c fbmcp-w fbmdr fbme fbmp fbma fbmq"

log()  { printf '\033[1;34m[deploy]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m  %s\n' "$*"; }
die()  { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; exit 1; }

# --- stack table (folder + Compose project name) ---
stack_dir() {
  case "$1" in
    monitoring)   printf '%s' "$FBMCP_STACKS_ROOT/fbmcp-docker-4.0.0-compose" ;;
    hotels)       printf '%s' "$FBMCP_STACKS_ROOT/fbmcp-docker-400-hotels" ;;
    school)       printf '%s' "$FBMCP_STACKS_ROOT/fbmcp-docker-400-school" ;;
    financial)    printf '%s' "$FBMCP_STACKS_ROOT/fbmcp-docker-400-financial" ;;
    real-estate)  printf '%s' "$FBMCP_STACKS_ROOT/fbmcp-docker-400-real-estate" ;;
    *) return 1 ;;
  esac
}
stack_project() {
  case "$1" in
    monitoring)   printf '%s' "fbmcp-docker-400-compose" ;;
    hotels)       printf '%s' "fbmcp-docker-400-hotels" ;;
    school)       printf '%s' "fbmcp-docker-400-school" ;;
    financial)    printf '%s' "fbmcp-docker-400-financial" ;;
    real-estate)  printf '%s' "fbmcp-docker-400-real-estate" ;;
    *) return 1 ;;
  esac
}

# --- module -> the compose services its image(s) produce ---
# fbme/fbmp/fbma/fbmq/fbmdr are C libraries baked into the fbmcp-w image; fbmcp-c's sandbox
# embeds the fbmcp-w image, so a library change rebuilds both.
# fbmcp-crud holds vertical CRUD APIs: real-estate (My houses) and monitoring (opt-in incident management).
# A stack that has no such service skips it (deploy-module.sh).
module_services() {
  case "$1" in
    daph)             printf '%s' "daph" ;;
    fbmcp-c)          printf '%s' "fbmcp-c fbmcp-w" ;;
    fbmcp-w|fbmcp-plugs)  printf '%s' "fbmcp-w" ;;
    fbme|fbmp|fbma|fbmq|fbmdr)  printf '%s' "fbmcp-w fbmcp-c" ;;
    fbmcp-ai)         printf '%s' "fbmcp-query fbmcp-admin fbmcp-assist fbmcp-houses-mcp" ;;
    fbmcp-crud)       printf '%s' "fbmcp-crud-real-estate fbmcp-crud-monitoring" ;;
    fbmcp-ml)         printf '%s' "fbmcp-ml" ;;
    all)              printf '%s' "fbmcp-w fbmcp-c daph fbmcp-query fbmcp-admin fbmcp-assist fbmcp-crud-real-estate fbmcp-crud-monitoring fbmcp-houses-mcp fbmcp-ml" ;;
    *) return 1 ;;
  esac
}

# --- product -> its issued license in fbmcp-l ---
license_src() {
  case "$1" in
    daph)    printf '%s' "$FBMCP_L/daph/issued/fbmcp-ci.lic" ;;
    fbmcp-c) printf '%s' "$FBMCP_L/fbmcp-c/issued/fbmcp-ci.lic" ;;
    fbmcp-w) printf '%s' "$FBMCP_L/fbmcp-w/issued/fbmcp-ci.lic" ;;
    fbmdr)   printf '%s' "$FBMCP_L/fbmdr/issued/fbmcp-ci.lic" ;;
    fbme)    printf '%s' "$FBMCP_L/fbme/issued/fbmcp-ci.lic" ;;
    fbmp)    printf '%s' "$FBMCP_L/fbmp/issued/fbmcp-ci.lic" ;;
    fbma)    printf '%s' "$FBMCP_L/fbma/issued/fbmcp-ci.lic" ;;
    fbmq)    printf '%s' "$FBMCP_L/fbmq/issued/fbmcp-ci.lic" ;;
    *) return 1 ;;
  esac
}

# Run a compose command scoped to one stack's folder and project name.
stack_compose() {
  local s=$1; shift
  docker compose -p "$(stack_project "$s")" --project-directory "$(stack_dir "$s")" "$@"
}

# Read one setting from a stack's .env, or fall back to a default.
env_get() {
  local dir=$1 key=$2 default=$3 v
  v=$(sed -n "s/^${key}=//p" "$dir/.env" 2>/dev/null | tail -n 1)
  [ -n "$v" ] && printf '%s' "$v" || printf '%s' "$default"
}

# Write the image version a stack now runs into its .env. Without this, the next
# command that reads .env (reset-and-ingest.sh, start-all.sh) would start the
# version named there before, and so undo the deploy.
save_version() {
  local s=$1 version=$2 dir old
  dir=$(stack_dir "$s")
  old=$(env_get "$dir" FBMCP_VERSION "")
  [ "$old" != "$version" ] || return 0
  if grep -q '^FBMCP_VERSION=' "$dir/.env"; then
    sed_i "s|^FBMCP_VERSION=.*|FBMCP_VERSION=$version|" "$dir/.env"
  else
    printf '\nFBMCP_VERSION=%s\n' "$version" >> "$dir/.env"
  fi
  log "$s: FBMCP_VERSION in .env is now $version (was ${old:-not set})"
}

# The secret fbmcp-c and fbmcp-assist share for the AI summaries of automatic
# reports. A stack whose compose file uses it and whose .env has none gets a
# random one; an existing value is never changed or printed.
ensure_report_secret() {
  local s=$1 dir
  dir=$(stack_dir "$s")
  grep -q FBMCP_REPORT_SECRET "$dir/docker-compose.yml" 2>/dev/null || return 0
  [ -z "$(env_get "$dir" FBMCP_REPORT_SECRET "")" ] || return 0
  command -v openssl >/dev/null 2>&1 || die "openssl is required to make FBMCP_REPORT_SECRET"
  printf '\n# fbmcp-c -> fbmcp-assist: the AI summary of automatic reports.\nFBMCP_REPORT_SECRET=%s\n' "$(openssl rand -hex 32)" >> "$dir/.env"
  log "$s: added a new FBMCP_REPORT_SECRET to .env"
}

# The Bearer token fbmcp-c sends fbmcp-ml on internal ML calls. A stack whose
# compose file uses it and whose .env has none gets a random one; an existing
# value is never changed or printed.
ensure_ml_secret() {
  local s=$1 dir
  dir=$(stack_dir "$s")
  grep -q FBMCP_ML_SECRET "$dir/docker-compose.yml" 2>/dev/null || return 0
  [ -z "$(env_get "$dir" FBMCP_ML_SECRET "")" ] || return 0
  command -v openssl >/dev/null 2>&1 || die "openssl is required to make FBMCP_ML_SECRET"
  printf '\n# fbmcp-c -> fbmcp-ml: internal ML engine Bearer token.\nFBMCP_ML_SECRET=%s\n' "$(openssl rand -hex 32)" >> "$dir/.env"
  log "$s: added a new FBMCP_ML_SECRET to .env"
}

# Portable in-place sed (macOS needs the empty -i argument; GNU sed does not).
sed_i() {
  if sed --version >/dev/null 2>&1; then
    sed -i "$@"
  else
    sed -i '' "$@"
  fi
}

# ---------------------------------------------------------------------------
# Readiness helpers: start what a stack needs and wait until it really answers,
# so a step never runs against a container that is down or still starting.
# ---------------------------------------------------------------------------

# The deployed auth stack (Keycloak + fbmcp-a). Its compose file uses Keycloak's
# existing volume as an external volume, so it is started from this folder and
# never from the repository's docker-compose.auth.yml.
FBMCP_AUTH_DIR="${FBMCP_AUTH_DIR:-$FBMCP_STACKS_ROOT/fbmcp-auth}"
# Seconds to wait for one service to become healthy.
FBMCP_WAIT_TIMEOUT="${FBMCP_WAIT_TIMEOUT:-300}"

# Docker Desktop must be running. On macOS, start it and wait for it.
require_docker() {
  command -v docker >/dev/null 2>&1 || die "docker is required"
  docker info >/dev/null 2>&1 && return 0
  if [ "$(uname)" = "Darwin" ]; then
    log "Docker is not running: starting Docker Desktop"
    open -a Docker >/dev/null 2>&1 || die "could not start Docker Desktop"
    i=0
    until docker info >/dev/null 2>&1; do
      i=$((i + 2)); [ "$i" -ge 180 ] && die "Docker Desktop did not start within 180s"
      sleep 2
    done
    log "Docker is running"
  else
    die "the Docker daemon is not running"
  fi
}

# Compose for the deployed auth stack.
auth_compose() {
  (cd "$FBMCP_AUTH_DIR" && docker compose -p fbmcp-auth -f docker-compose.auth.yml "$@")
}

# Health of one container: healthy, unhealthy, starting, running (no
# healthcheck), exited, ... or "missing".
container_health() {
  [ -n "${1:-}" ] || { printf 'missing'; return; }
  docker inspect -f '{{if .State.Health}}{{if eq .State.Status "running"}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}{{else}}{{.State.Status}}{{end}}' "$1" 2>/dev/null \
    || printf 'missing'
}

# wait_container <label> <id-command...>: wait until the container the command
# names is healthy (or running, when it has no healthcheck). On failure, show its
# last log lines and stop.
wait_container() {
  local label=$1 waited=0 id st; shift
  while :; do
    id=$("$@" 2>/dev/null | head -n 1)
    st=$(container_health "$id")
    case "$st" in
      healthy|running) return 0 ;;
      unhealthy|exited|dead)
        warn "$label is $st; last log lines:"
        [ -n "$id" ] && docker logs --tail 40 "$id" 2>&1 | sed 's/^/    /'
        die "$label did not start" ;;
    esac
    [ "$waited" -ge "$FBMCP_WAIT_TIMEOUT" ] && {
      warn "$label still '$st' after ${FBMCP_WAIT_TIMEOUT}s; last log lines:"
      [ -n "$id" ] && docker logs --tail 40 "$id" 2>&1 | sed 's/^/    /'
      die "$label did not become healthy"
    }
    sleep 2; waited=$((waited + 2))
  done
}

# wait_healthy <stack> <service...>
wait_healthy() {
  local s=$1 svc; shift
  for svc in "$@"; do
    wait_container "$s/$svc" stack_compose "$s" ps -a -q "$svc"
  done
}

# Keycloak and fbmcp-a must be up: every app stack checks tokens there.
ensure_auth() {
  [ -f "$FBMCP_AUTH_DIR/docker-compose.auth.yml" ] \
    || die "auth stack not found: $FBMCP_AUTH_DIR/docker-compose.auth.yml"
  if [ "$(container_health "$(auth_compose ps -q keycloak 2>/dev/null)")" = healthy ] \
     && [ "$(container_health "$(auth_compose ps -q fbmcp-a 2>/dev/null)")" = healthy ]; then
    return 0
  fi
  log "auth: starting Keycloak and fbmcp-a"
  auth_compose up -d >/dev/null
  wait_container "auth/keycloak" auth_compose ps -q keycloak
  wait_container "auth/fbmcp-a" auth_compose ps -q fbmcp-a
  log "auth: ready"
}

# The monitoring stack's compose options: it owns the Caddy proxy (profile proxy).
stack_profile() {
  [ "$1" = monitoring ] && printf '%s' "--profile proxy" || true
}

# Caddy runs in the monitoring stack and owns the edge network every other stack
# joins. Start it alone (not the whole monitoring stack) when it is not running.
ensure_proxy() {
  local st
  st=$(container_health "$(stack_compose monitoring --profile proxy ps -q proxy 2>/dev/null)")
  [ "$st" = running ] && return 0
  log "proxy: starting Caddy (monitoring stack)"
  stack_compose monitoring --profile proxy up -d --pull never --no-deps proxy >/dev/null
  wait_container "proxy" stack_compose monitoring --profile proxy ps -q proxy
}

# fbmcp-w shares fbmcp-c's network. If fbmcp-c was recreated but the agent was
# not, the agent is left in a dead network (connection refused): recreate it.
fix_agent_network() {
  local s=$1 c w mode full
  c=$(stack_compose "$s" ps -q fbmcp-c 2>/dev/null)
  w=$(stack_compose "$s" ps -q fbmcp-w 2>/dev/null)
  [ -n "$c" ] && [ -n "$w" ] || return 0
  mode=$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$w" 2>/dev/null)
  full=$(docker inspect -f '{{.Id}}' "$c")
  if [ "$mode" != "container:$full" ]; then
    log "$s: agent was attached to an old fbmcp-c; recreating it"
    stack_compose "$s" up -d --pull never --no-deps --force-recreate fbmcp-w >/dev/null
  fi
}

# Check the portal and the API through Caddy, as a browser would. Prints the
# portal address. Returns 1 when either does not answer.
smoke_check() {
  local s=$1 dir portal api ok url code i
  dir=$(stack_dir "$s")
  portal=$(env_get "$dir" DAPH_URL "")
  api=$(env_get "$dir" FBMCPC_URL "")
  ok=0
  for url in "$portal" "${api:+$api/health/ready}"; do
    [ -n "$url" ] || continue
    code=000; i=0
    while [ "$i" -lt 30 ]; do
      code=$(curl -sk -o /dev/null -m 5 -w '%{http_code}' "$url" 2>/dev/null || true)
      [ "$code" = 200 ] && break
      sleep 2; i=$((i + 2))
    done
    if [ "$code" != 200 ]; then
      warn "$s: $url answered $code"
      ok=1
    fi
  done
  # Every stack has a service named daph on the shared network: check that this address opens this stack's own portal.
  if [ -n "$portal" ] && [ -n "$api" ] \
    && ! curl -sk -m 5 "$portal/config.json" 2>/dev/null | grep -qF "\"$api\""; then
    warn "$s: $portal opens another stack's portal (its config.json does not name $api)"
    ok=1
  fi
  [ "$ok" -eq 0 ] && log "$s: ready at $portal"
  return "$ok"
}
