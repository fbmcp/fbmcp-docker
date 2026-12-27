#!/usr/bin/env bash
# Set, unset or show any environment variable of one service in a deployed stack.
# The value is written to the stack's .env file (a backup is kept next to it), then
# the service is recreated so its container starts with the new value.
#
# Usage:
#   set-env.sh <stack> <service> KEY=VALUE [KEY=VALUE ...]   set variables
#   set-env.sh <stack> <service> --unset KEY [KEY ...]       remove variables from .env
#   set-env.sh <stack> <service> --show [KEY ...]            show the .env value and the running container's value
#   set-env.sh <stack> <service> --vars                      list the variables this service uses in its compose file
#   set-env.sh <stack> --services                            list the services of a stack
#
# Options:
#   --no-restart   change .env only; the service keeps its current container until it is recreated
#
# Stacks: monitoring, hotels, school, financial, real-estate, auth
# Example:
#   set-env.sh hotels fbmcp-assist LLM_ALLOWED_HOSTS=host.docker.internal,localhost
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

usage() {
  sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

# --- stack and file locations (the auth deployment is not in stack_dir) ---
valid_stack() {
  case "$1" in
    monitoring|hotels|school|financial|real-estate|auth) ;;
    *) die "unknown stack '$1' (monitoring, hotels, school, financial, real-estate, auth)" ;;
  esac
}
stack_home() {
  if [ "$1" = auth ]; then printf '%s' "$FBMCP_AUTH_DIR"; else stack_dir "$1"; fi
}
compose_file() {
  if [ "$1" = auth ]; then
    printf '%s' "$FBMCP_AUTH_DIR/docker-compose.auth.yml"
  else
    printf '%s' "$(stack_dir "$1")/docker-compose.yml"
  fi
}
# Compose for any stack, including the auth deployment.
stack_compose_any() {
  local s=$1; shift
  if [ "$s" = auth ]; then
    docker compose -p fbmcp-auth --project-directory "$FBMCP_AUTH_DIR" \
      -f "$FBMCP_AUTH_DIR/docker-compose.auth.yml" "$@"
  else
    stack_compose "$s" "$@"
  fi
}

# Print the lines of one service from a compose file (from "  name:" to the next service).
service_block() {
  awk -v svc="$2" '
    /^  [A-Za-z0-9_.-]+:[[:space:]]*$/ { inside = ($0 ~ ("^  " svc ":[[:space:]]*$")) }
    /^[^ #]/ { inside = 0 }
    inside { print }
  ' "$1"
}
# Names of the variables a service block references as ${NAME}.
service_vars() {
  service_block "$1" "$2" | grep -o '\${[A-Za-z_][A-Za-z0-9_]*' | sed 's/^\${//' | sort -u || true
}

# --- .env editing (awk reads values from the environment, so no escaping is needed) ---
env_upsert() { # env_upsert <file> KEY VALUE
  local f=$1 tmp
  tmp=$(mktemp "$f.XXXXXX")
  K="$2" V="$3" awk '
    BEGIN { k = ENVIRON["K"]; v = ENVIRON["V"]; done = 0 }
    index($0, k "=") == 1 { if (!done) print k "=" v; done = 1; next }
    { print }
    END { if (!done) print k "=" v }
  ' "$f" > "$tmp"
  cat "$tmp" > "$f"   # keeps the file mode of .env
  rm -f "$tmp"
}
env_drop() { # env_drop <file> KEY
  local f=$1 tmp
  tmp=$(mktemp "$f.XXXXXX")
  K="$2" awk 'BEGIN { k = ENVIRON["K"] } index($0, k "=") != 1 { print }' "$f" > "$tmp"
  cat "$tmp" > "$f"
  rm -f "$tmp"
}
env_value() { # current value in .env (last one wins, as in Compose), or nothing
  sed -n "s/^$2=//p" "$1" 2>/dev/null | tail -n 1
}

# Make sure the .env file exists and keep a timestamped backup of it before a change.
backup_env() {
  local f=$1
  if [ -f "$f" ]; then
    cp -p "$f" "$f.bak-$(date +%Y%m%d-%H%M%S)"
  else
    : > "$f"
  fi
}

# Running container of a service, or nothing.
container_of() {
  stack_compose_any "$1" ps -q "$2" 2>/dev/null | head -n 1 || true
}

# Recreate one service so it picks up the .env values, then wait until it is healthy.
recreate() {
  local s=$1 svc=$2
  require_docker
  log "$s/$svc: recreating the container with the new values"
  stack_compose_any "$s" up -d --no-deps --force-recreate --pull never "$svc" >/dev/null
  wait_container "$s/$svc" stack_compose_any "$s" ps -a -q "$svc"
  log "$s/$svc: running"
}

# Other services of the same stack that read this variable keep the old value until recreated.
warn_other_users() {
  local s=$1 svc=$2 key=$3 file other vars
  file=$(compose_file "$s")
  for other in $(stack_compose_any "$s" config --services 2>/dev/null); do
    [ "$other" = "$svc" ] && continue
    vars=$(service_vars "$file" "$other")
    if grep -qx "$key" <<< "$vars"; then
      warn "$s/$other also reads $key; it keeps its old value until it is recreated (run set-env.sh $s $other --show $key)"
    fi
  done
}

# --- arguments ---
[ $# -ge 1 ] || usage 1
case "$1" in -h|--help) usage 0 ;; esac
STACK=$1; shift
valid_stack "$STACK"
[ -f "$(compose_file "$STACK")" ] || die "no compose file for stack $STACK: $(compose_file "$STACK")"

if [ "${1:-}" = "--services" ]; then
  stack_compose_any "$STACK" config --services
  exit 0
fi
[ $# -ge 1 ] || usage 1
SVC=$1; shift

MODE="set"
NO_RESTART=0
ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --unset)      MODE="unset" ;;
    --show)       MODE=show ;;
    --vars)       MODE=vars ;;
    --no-restart) NO_RESTART=1 ;;
    -h|--help)    usage 0 ;;
    *)            ARGS+=("$1") ;;
  esac
  shift
done

FILE=$(compose_file "$STACK")
HOME_DIR=$(stack_home "$STACK")
ENV_FILE="$HOME_DIR/.env"
SERVICES=$(stack_compose_any "$STACK" config --services 2>/dev/null)
grep -qx "$SVC" <<< "$SERVICES" \
  || die "service '$SVC' is not in stack $STACK (run: set-env.sh $STACK --services)"

# --- modes that change nothing ---
if [ "$MODE" = vars ]; then
  service_vars "$FILE" "$SVC"
  exit 0
fi

if [ "$MODE" = show ]; then
  [ ${#ARGS[@]} -gt 0 ] || die "--show needs at least one KEY"
  c=$(container_of "$STACK" "$SVC")
  for key in ${ARGS[@]+"${ARGS[@]}"}; do
    printf '%s = %s  (.env)\n' "$key" "$(env_value "$ENV_FILE" "$key")"
    if [ -n "$c" ]; then
      printf '%s = %s  (running container)\n' "$key" \
        "$(docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$c" | sed -n "s/^$key=//p" | head -n 1)"
    fi
  done
  exit 0
fi

# --- changing modes: validate first ---
[ ${#ARGS[@]} -gt 0 ] || usage 1
for arg in ${ARGS[@]+"${ARGS[@]}"}; do
  if [ "$MODE" = set ]; then
    case "$arg" in
      *=*) ;;
      *) die "expected KEY=VALUE, got '$arg'" ;;
    esac
    key=${arg%%=*}
    [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "invalid variable name '$key'"
    value=${arg#*=}
    case "$value" in *$'\n'*|*\'*) die "$key: the value cannot contain a new line or a single quote" ;; esac
    if ! grep -qF "$key" "$FILE"; then
      warn "$key does not appear in the compose file; it only takes effect if the image reads it"
    fi
  else
    [[ "$arg" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || die "invalid variable name '$arg'"
  fi
done

# --- apply ---
backup_env "$ENV_FILE"
if [ "$MODE" = set ]; then
  for arg in "${ARGS[@]}"; do
    key=${arg%%=*}
    value=${arg#*=}
    # Values with spaces, '#' or '$' are quoted so Compose reads them whole.
    case "$value" in *[[:space:]]*|*'#'*|*'$'*) value="'$value'" ;; esac
    env_upsert "$ENV_FILE" "$key" "$value"
    log "$STACK/$SVC: $key set in $ENV_FILE"
    warn_other_users "$STACK" "$SVC" "$key"
  done
else
  for key in "${ARGS[@]}"; do
    env_drop "$ENV_FILE" "$key"
    log "$STACK/$SVC: $key removed from $ENV_FILE"
    warn_other_users "$STACK" "$SVC" "$key"
  done
fi

if [ "$NO_RESTART" -eq 1 ]; then
  warn "$STACK/$SVC was not recreated (--no-restart); it still runs its old values"
else
  recreate "$STACK" "$SVC"
fi
