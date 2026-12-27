#!/usr/bin/env bash
# Manage LLM_ALLOWED_HOSTS: the model hosts the fbmcp-assist service accepts.
# Fixes the error "the host localhost is not allowed; the server's operator lists model hosts in LLM_ALLOWED_HOSTS".
#
# Usage:
#   set-llm-allowed-hosts.sh --show                     show the list in each stack
#   set-llm-allowed-hosts.sh --add HOST [HOST ...]      add hosts, keep the others
#   set-llm-allowed-hosts.sh --remove HOST [HOST ...]   remove hosts
#   set-llm-allowed-hosts.sh --set HOST[,HOST ...]      replace the whole list
#
# Options:
#   --stack S      change only this stack (monitoring, hotels, school, financial, real-estate); repeatable
#
# Without --stack, every app stack is changed. Each change goes through set-env.sh,
# which recreates fbmcp-assist so the new list takes effect.
# Hosts are names or addresses only: no scheme, port or path (use LLM_BASE_URL for the URL).
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SERVICE=fbmcp-assist
DEFAULT_HOSTS=host.docker.internal   # the default in docker-compose.yml

usage() {
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-0}"
}

valid_host() {
  [[ "$1" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*$ ]]
}

contains() { # contains <needle> <items...>
  local needle=$1 x; shift
  for x in ${1+"$@"}; do [ "$x" = "$needle" ] && return 0; done
  return 1
}

# Current list of one stack, from its .env (or the compose default).
current_hosts() {
  local v
  v=$(sed -n 's/^LLM_ALLOWED_HOSTS=//p' "$(stack_dir "$1")/.env" 2>/dev/null | tail -n 1 || true)
  printf '%s' "${v:-$DEFAULT_HOSTS}"
}

# Does this stack run fbmcp-assist?
has_assist() {
  grep -q "^  $SERVICE:" "$(stack_dir "$1")/docker-compose.yml" 2>/dev/null
}

MODE=""
OPS=()
STACKS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --show)   MODE=show ;;
    --add)    MODE=add ;;
    --remove) MODE=remove ;;
    --set)    MODE="set" ;;
    --stack)  shift; [ $# -gt 0 ] || die "--stack needs a name"; STACKS+=("$1") ;;
    -h|--help) usage 0 ;;
    *)        OPS+=("$1") ;;
  esac
  shift
done
[ -n "$MODE" ] || usage 1

if [ ${#STACKS[@]} -eq 0 ]; then
  read -ra STACKS <<< "$ALL_STACKS"
fi
for s in "${STACKS[@]}"; do
  case "$s" in
    monitoring|hotels|school|financial|real-estate) ;;
    *) die "unknown stack '$s' (monitoring, hotels, school, financial, real-estate)" ;;
  esac
done

if [ "$MODE" = show ]; then
  for s in "${STACKS[@]}"; do
    has_assist "$s" || continue
    printf '%-12s LLM_ALLOWED_HOSTS=%s\n' "$s" "$(current_hosts "$s")"
  done
  exit 0
fi

[ ${#OPS[@]} -gt 0 ] || die "give at least one host"
# --set takes a comma-separated list; --add/--remove take hosts as separate words or commas.
NEW_HOSTS=()
for item in "${OPS[@]}"; do
  IFS=',' read -r -a parts <<< "$item"
  for h in ${parts[@]+"${parts[@]}"}; do
    h=${h// /}
    [ -n "$h" ] || continue
    valid_host "$h" || die "'$h' is not a host name (no scheme, port or path, e.g. localhost)"
    contains "$h" ${NEW_HOSTS[@]+"${NEW_HOSTS[@]}"} || NEW_HOSTS+=("$h")
  done
done
[ ${#NEW_HOSTS[@]} -gt 0 ] || die "no valid host given"

for s in "${STACKS[@]}"; do
  has_assist "$s" || { log "$s: no $SERVICE service, skipped"; continue; }

  cur=()
  IFS=',' read -r -a cur <<< "$(current_hosts "$s")"
  result=()
  case "$MODE" in
    set)
      result=("${NEW_HOSTS[@]}") ;;
    add)
      for h in ${cur[@]+"${cur[@]}"}; do h=${h// /}; [ -n "$h" ] && { contains "$h" ${result[@]+"${result[@]}"} || result+=("$h"); }; done
      for h in "${NEW_HOSTS[@]}"; do contains "$h" ${result[@]+"${result[@]}"} || result+=("$h"); done ;;
    remove)
      for h in ${cur[@]+"${cur[@]}"}; do h=${h// /}; [ -n "$h" ] || continue; contains "$h" "${NEW_HOSTS[@]}" || { contains "$h" ${result[@]+"${result[@]}"} || result+=("$h"); }; done ;;
  esac

  [ ${#result[@]} -gt 0 ] || die "$s: the list would be empty; nothing would be allowed"
  new=$(IFS=','; printf '%s' "${result[*]}")
  old=$(current_hosts "$s")
  if [ "$new" = "$old" ]; then
    log "$s: LLM_ALLOWED_HOSTS already $new"
    continue
  fi
  log "$s: LLM_ALLOWED_HOSTS $old -> $new"
  "$SCRIPT_DIR/set-env.sh" "$s" "$SERVICE" "LLM_ALLOWED_HOSTS=$new"
done
