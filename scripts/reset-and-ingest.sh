#!/usr/bin/env bash
# Wipe a stack's fbmcp-c data (events, workflows, agents), re-register its
# workflows from fbmcp-workflows, and restart the agent so it re-ingests input/.
# For the real-estate stack it also fills the real-estate API's database
# (My houses) with sample houses, bookings, maintenance and money.
# Keycloak's database (kcdata) and the licenses are never touched: only the
# fbmcp-c postgres data, the real-estate API's data and the agent's working
# volume are reset.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/_common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [options] [stack ...]

stack   one of: $ALL_STACKS   (default: every stack)

For each stack: truncates the fbmcp-c tables (events, rows, runs, workflows,
agents, dashboards...), deletes the automatic reports (they are made again from
the new data; reports written by hand stay), inserts its workflows at revision 1, creates its agent
with a fresh token (written into the stack's .env), clears the agent's /data
volume and restarts the agent, which then re-reads input/ and ingests it.

For real-estate it also replaces the houses in the real-estate API's database
(fbmcp_crud_real_estate) with a sample portfolio for every Keycloak user of the
fbmcp realm (scripts/seed-real-estate.py).

Anything the reset needs is started first: Docker Desktop, Keycloak + fbmcp-a,
Caddy, and the stack's own database and fbmcp-c. At the end the script waits
for each agent's first ingest cycle and checks the portal through Caddy.

Options:
  --no-restart   wipe and re-register, but do not reset the agent volume / restart
  --no-wait      do not wait for the first ingest cycle
  --no-sample    real-estate: keep the houses in the real-estate API's database
  -n             dry run: print what would happen, change nothing (nothing is wiped
                 or ingested)
  -h             show this help
EOF
}

require_docker
command -v python3 >/dev/null 2>&1 || die "python3 is required"

NO_RESTART=0; DRY=0; NO_WAIT=0; NO_SAMPLE=0
# Seconds to wait for each agent's first ingest cycle.
INGEST_TIMEOUT="${INGEST_TIMEOUT:-900}"
while [ $# -gt 0 ]; do
  case "$1" in
    --no-restart) NO_RESTART=1 ;;
    --no-wait) NO_WAIT=1 ;;
    --no-sample) NO_SAMPLE=1 ;;
    -n) DRY=1 ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option: $1" ;;
    *) break ;;
  esac
  shift
done

if [ $# -ge 1 ]; then STACKS=$*; else STACKS=$ALL_STACKS; fi
for s in $STACKS; do
  stack_dir "$s" >/dev/null 2>&1 || die "unknown stack '$s' (one of: $ALL_STACKS)"
  [ -d "$(stack_dir "$s")" ] || die "stack folder not found: $(stack_dir "$s")"
done

# Fill the real-estate API's database with sample data, owned by every user of
# the fbmcp realm (a house belongs to its owner's Keycloak subject).
seed_real_estate() {
  local s=$1 pg_user=$2 sample=$3 owners
  # The API applies its migrations on start: wait for it, so the tables exist.
  stack_compose "$s" up -d --pull never fbmcp-crud-real-estate >/dev/null
  wait_healthy "$s" fbmcp-crud-real-estate
  owners=$(auth_compose exec -T keycloak-postgres psql -U "$(env_get "$FBMCP_AUTH_DIR" KEYCLOAK_DB_USER keycloak)" \
    -d keycloak -At -c "SELECT u.id FROM user_entity u JOIN realm r ON r.id = u.realm_id
                        WHERE r.name = 'fbmcp' AND u.service_account_client_link IS NULL ORDER BY u.username")
  if [ -z "$owners" ]; then
    warn "$s: no users in the fbmcp realm yet; sample houses skipped (sign up, then run the reset again)"
    return 0
  fi
  python3 "$SCRIPT_DIR/seed-real-estate.py" "$sample" $owners
  stack_compose "$s" exec -T postgres \
    psql -q -U "$pg_user" -d fbmcp_crud_real_estate --set=ON_ERROR_STOP=1 -f - < "$sample" >/dev/null
  log "$s: sample houses, bookings, maintenance and ledger added for $(printf '%s\n' $owners | wc -l | tr -d ' ') user(s)"
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if [ "$DRY" -eq 0 ]; then
  ensure_auth
  ensure_proxy
fi

started_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
for s in $STACKS; do
  dir=$(stack_dir "$s")
  project=$(stack_project "$s")
  pg_user=$(env_get "$dir" POSTGRES_USER fbmcpc)
  pg_db=$(env_get "$dir" POSTGRES_DB fbmcpc)
  instance_id=$(env_get "$dir" FBMCP_INSTANCE_ID "")

  seed="$tmp/$s-seed.sql"
  tokenf="$tmp/$s-token"

  log "$s: generating seed (agent '${instance_id:-default}')"
  wf_ids=$(FBMCP_WORKFLOWS="$FBMCP_WORKFLOWS" \
           FBMCP_HOTEL_WORKFLOWS="$FBMCP_HOTEL_WORKFLOWS" \
           FBMCP_INSTANCE_ID="$instance_id" \
           python3 "$SCRIPT_DIR/seed.py" "$s" "$seed" "$tokenf")
  token=$(cat "$tokenf")

  if [ "$DRY" -eq 1 ]; then
    echo "dry: $s -> start postgres + fbmcp-c and wait until healthy"
    echo "dry: $s -> apply $seed to postgres ($pg_user/$pg_db)"
    echo "dry: $s -> set FBMCP_API_TOKEN=<new prefix ${token:0:8}...>, FBMCP_WORKFLOWS=$wf_ids"
    echo "dry: $s -> reset ${project}_agent_data and start the whole stack"
    [ "$s" = real-estate ] && [ "$NO_SAMPLE" -eq 0 ] \
      && echo "dry: $s -> replace the houses in fbmcp_crud_real_estate with sample data for every fbmcp realm user"
    continue
  fi

  ensure_report_secret "$s"
  ensure_ml_secret "$s"
  # The seed needs the database, and must not race fbmcp-c's start-up migrations:
  # start both and wait until fbmcp-c is ready.
  log "$s: starting postgres and fbmcp-c"
  stack_compose "$s" $(stack_profile "$s") up -d --pull never postgres fbmcp-c >/dev/null
  wait_healthy "$s" postgres fbmcp-c

  # Stop the agent before truncating, so nothing writes mid-reset.
  stack_compose "$s" rm -sf fbmcp-w >/dev/null 2>&1 || true

  # Wipe + re-register. Keycloak's kcdata and the licenses are untouched.
  stack_compose "$s" exec -T postgres \
    psql -q -U "$pg_user" -d "$pg_db" --set=ON_ERROR_STOP=1 -f - < "$seed" >/dev/null

  # Point the stack's .env at the fresh token and workflow list.
  sed_i "s|^FBMCP_API_TOKEN=.*|FBMCP_API_TOKEN=$token|" "$dir/.env"
  sed_i "s|^FBMCP_WORKFLOWS=.*|FBMCP_WORKFLOWS=$wf_ids|" "$dir/.env"
  log "$s: workflows registered, agent token updated (prefix ${token:0:8})"

  if [ "$NO_RESTART" -eq 0 ]; then
    docker volume rm "${project}_agent_data" >/dev/null 2>&1 || true
    # Start the whole stack: the agent with its new token, and the portal.
    stack_compose "$s" $(stack_profile "$s") up -d --pull never >/dev/null
    fix_agent_network "$s"
    log "$s: agent restarted; it re-reads input/ and ingests"
  else
    no_restart_services="postgres fbmcp-c daph fbmcp-query fbmcp-admin fbmcp-assist"
    if stack_compose "$s" $(stack_profile "$s") config --services 2>/dev/null | grep -x 'fbmcp-ml' >/dev/null; then
      no_restart_services="$no_restart_services fbmcp-ml"
    fi
    stack_compose "$s" $(stack_profile "$s") up -d --pull never $no_restart_services >/dev/null
    log "$s: seeded; agent not restarted (--no-restart)"
  fi
  wait_healthy "$s" daph

  if [ "$s" = real-estate ] && [ "$NO_SAMPLE" -eq 0 ]; then
    seed_real_estate "$s" "$pg_user" "$tmp/$s-sample.sql"
  fi
done

if [ "$DRY" -eq 1 ]; then
  log "dry run: nothing was wiped or ingested (drop -n to run it)"
  exit 0
fi

# Wait for each agent's first ingest cycle (they run side by side), then check
# every portal through Caddy.
failed=""
if [ "$NO_RESTART" -eq 0 ] && [ "$NO_WAIT" -eq 0 ]; then
  log "waiting for the first ingest cycle of: $STACKS (up to ${INGEST_TIMEOUT}s; Ctrl+C stops waiting, ingest goes on)"
  pending=$STACKS; waited=0
  while [ -n "$pending" ]; do
    still=""
    for s in $pending; do
      w=$(stack_compose "$s" ps -a -q fbmcp-w 2>/dev/null | head -n 1)
      if [ "$(container_health "$w")" != running ]; then
        warn "$s: the agent stopped; last log lines:"
        docker logs --tail 30 "$w" 2>&1 | sed 's/^/    /'
        failed="$failed $s"
        continue
      fi
      line=$(docker logs --since "$started_at" "$w" 2>&1 | grep -E 'cycle ([^ ]+:|skipped)|source [^ ]+ run [^ ]+:' | head -n 1 || true)
      if [ -n "$line" ]; then
        case "$line" in
          *succeeded*) log "$s: $line" ;;
          *) warn "$s: $line"; failed="$failed $s" ;;
        esac
      else
        still="$still $s"
      fi
    done
    pending=$still
    [ -z "$pending" ] && break
    if [ "$waited" -ge "$INGEST_TIMEOUT" ]; then
      warn "no ingest cycle yet for:$pending (still running; follow it with: docker logs -f <project>-fbmcp-w-1)"
      break
    fi
    sleep 5; waited=$((waited + 5))
  done
fi

for s in $STACKS; do
  smoke_check "$s" || failed="$failed $s"
done

[ -z "$failed" ] || die "finished with problems in:$failed (see the warnings above)"
log "done"
