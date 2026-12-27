#!/usr/bin/env python3
"""Generate a fbmcp-c seed (wipe + re-register) for one stack, from the workflow
JSONs in fbmcp-workflows. Used by reset-and-ingest.sh.

Mirrors the seeding logic of fbmcp-deploy/4.0.0/prepare_stacks.py, but only
emits SQL: it truncates the fbmcp-c data tables (events, rows, runs, workflows,
agents, dashboards...) and re-inserts the stack's workflows at revision 1, its
agent, and a fresh agent token.

Usage: seed.py <stack> <seed.sql> <token-file>

Reads FBMCP_WORKFLOWS, FBMCP_HOTEL_WORKFLOWS and FBMCP_INSTANCE_ID from the
environment. Prints the comma-joined workflow ids on stdout.
"""

import base64
import hashlib
import json
import os
import secrets
import sys
import uuid
from pathlib import Path

stack = sys.argv[1]
seed_path = Path(sys.argv[2])
token_path = Path(sys.argv[3])

WF = Path(os.environ["FBMCP_WORKFLOWS"])
HOTELS = Path(os.environ["FBMCP_HOTEL_WORKFLOWS"])

# Two `file` workflows sharing one input folder need extract.match, or each reads
# the other's files.
MATCH_GLOBS = {
    "financial-binance-klines": ["*-1h-*.csv"],
    "financial-equities-ohlcv": ["equities-*.csv"],
    "hotel-bookings": ["bookings.csv"],
    "hotel-daily-operations": ["daily_operations.csv"],
    "hotel-pnl-monthly": ["usali_pnl_monthly.csv"],
}

STACKS = {
    "monitoring": {
        "agent": "docker-agent-01",
        "label": "Monitoring",
        "workflows": [
            WF / "alwayson/unhandled-exceptions.json",
            WF / "alwayson/reboots.json",
            WF / "alwayson/out-of-service-time.json",
            WF / "alwayson/supervisor-time.json",
            WF / "alwayson/sessions.json",
            WF / "alwayson/cash-deposits.json",
            WF / "alwayson/cheque-deposits.json",
            WF / "alwayson/withdrawals.json",
            WF / "alwayson/cash-deposit-outcomes.json",
            WF / "alwayson/cheque-deposit-outcomes.json",
        ],
    },
    "school": {
        "agent": "school-agent",
        "label": "School",
        "workflows": [
            WF / "school/school-grades.json",
            WF / "school/school-incidents.json",
            WF / "school/school-incident-flows.json",
            WF / "school/school-students.json",
            WF / "school/school-wellbeing.json",
        ],
    },
    "financial": {
        "agent": "financial-agent",
        "label": "Financial",
        "workflows": [
            WF / "financial/financial-binance-klines.json",
            WF / "financial/financial-equities-ohlcv.json",
        ],
    },
    "real-estate": {
        "agent": "real-estate-agent",
        "label": "Real estate",
        "workflows": [
            # They fetch their data themselves (FBMCP_PLUGS in the stack's .env). The Abu Dhabi register needs a key first.
            WF / "real-estate/real-estate-dubai-price-index.json",
            WF / "real-estate/real-estate-dubai-buildings.json",
            WF / "real-estate/real-estate-dubai-sales.json",
            WF / "real-estate/real-estate-listings-provident.json",
            WF / "real-estate/real-estate-listings-nas-luxury.json",
            WF / "real-estate/real-estate-listings-moonstay.json",
            WF / "real-estate/real-estate-listings-skoreal.json",
            WF / "real-estate/real-estate-listings-invista.json",
            WF / "real-estate/real-estate-listings-kentriki.json",
            WF / "real-estate/real-estate-listings-barnes.json",
            WF / "real-estate/real-estate-listings-greca-house.json",
            WF / "real-estate/real-estate-dubai-rents.json",
        ],
    },
    "hotels": {
        "agent": "hotels-agent",
        "label": "Hotels",
        "workflows": [
            HOTELS / "hotel-bookings.json",
            HOTELS / "hotel-daily-operations.json",
            HOTELS / "hotel-pnl-monthly.json",
        ],
    },
}

# The fbmcp-c data tables to empty. Keycloak lives in its own database (kcdata),
# so users, roles and sessions survive. licenses/license_state/portal_users are
# deliberately left alone.
WIPE_TABLES = """\
run_events, run_categories, run_rule_summaries, run_measures, run_subject_dims,
run_summaries, runs, work_items,
row_segments, row_rollup_1m, row_rollup_num_1m, rule_rollup_1m,
row_keys, row_history, ingest_requests, source_cursors, sources,
audit_entries, audit_chains,
dashboards, dashboard_shares, saved_filters, usage_events, portal_actions,
alert_instances, alert_transitions, alert_silences, notification_deliveries,
change_events, trace_spans, topology_edges,
workflow_groups, workflow_revisions, workflows,
agents, agent_credentials"""


# Automatic reports are made from the data that is wiped, so they go with it. Their schedules keep the
# operators' choices and start again; reports written by hand stay.
AUTO_REPORTS_SQL = """\
DELETE FROM report_documents WHERE cadence IS NOT NULL;
UPDATE report_schedules SET last_from = NULL, last_at = NULL, last_no_data = false;

"""


def b64(text: str) -> str:
    return base64.b64encode(text.encode()).decode()


def token() -> tuple[str, str, str]:
    t = "fbc_" + base64.urlsafe_b64encode(secrets.token_bytes(32)).decode().rstrip("=")
    return t, hashlib.sha256(t.encode()).hexdigest(), t[:8]


def load_workflow(path: Path) -> dict:
    cfg = json.loads(path.read_text())
    if cfg["id"] in MATCH_GLOBS:
        extract = cfg.setdefault("extract", {})
        match = extract.setdefault("match", {})
        match["globs"] = MATCH_GLOBS[cfg["id"]]
    return cfg


def workflow_sql(configs: list[dict]) -> str:
    out = []
    for cfg in configs:
        cfg_id = cfg["id"]
        description = cfg.get("description") or ""
        schema = int(cfg.get("schemaVersion") or 0)
        cfg_json = json.dumps(cfg, separators=(",", ":"), ensure_ascii=False)
        out.append(
            "INSERT INTO workflows (id, latest_revision, description, created_at, updated_at, thresholds)\n"
            f"VALUES ('{cfg_id}', 1, convert_from(decode('{b64(description)}','base64'),'UTF8'), now(), now(), NULL)\n"
            "ON CONFLICT (id) DO UPDATE SET latest_revision = 1, description = EXCLUDED.description, updated_at = now();"
        )
        out.append(
            "INSERT INTO workflow_revisions (workflow_id, revision, config, hash, schema_version, warnings, source, agent_id, updated_by, user_id, updated_at)\n"
            f"VALUES ('{cfg_id}', 1, convert_from(decode('{b64(cfg_json)}','base64'),'UTF8')::jsonb, NULL, {schema}, NULL, 'portal', NULL, 'deploy', NULL, now())\n"
            "ON CONFLICT (workflow_id, revision) DO UPDATE SET config = EXCLUDED.config, hash = NULL, schema_version = EXCLUDED.schema_version, warnings = NULL, source = EXCLUDED.source, updated_by = EXCLUDED.updated_by, updated_at = now();"
        )
    return "\n\n".join(out)


def agent_sql(agent_id: str, label: str, token_hash: str, prefix: str, ids: list[str]) -> str:
    arr = ", ".join(f"'{i}'" for i in ids)
    return (
        "INSERT INTO agents (id, display_name, workflows, disabled, created_at, created_by)\n"
        f"VALUES ('{agent_id}', '{label} agent', ARRAY[{arr}]::text[], false, now(), 'deploy')\n"
        "ON CONFLICT (id) DO NOTHING;\n\n"
        "INSERT INTO agent_credentials (id, agent_id, name, token_hash, token_prefix, created_at, created_by, expires_at)\n"
        f"VALUES ('{uuid.uuid4()}', '{agent_id}', 'deploy token', decode('{token_hash}','hex'), '{prefix}', now(), 'deploy', now() + interval '365 days')\n"
        "ON CONFLICT (token_hash) DO NOTHING;"
    )


def main() -> None:
    if stack not in STACKS:
        sys.exit(f"unknown stack: {stack}")
    spec = STACKS[stack]
    configs = [load_workflow(p) for p in spec["workflows"]]
    ids = [c["id"] for c in configs]
    agent_id = os.environ.get("FBMCP_INSTANCE_ID") or spec["agent"]
    tok, tok_hash, prefix = token()

    seed = (
        "BEGIN;\n\n"
        f"TRUNCATE TABLE {WIPE_TABLES} RESTART IDENTITY CASCADE;\n\n"
        + AUTO_REPORTS_SQL
        + workflow_sql(configs)
        + "\n\n"
        + agent_sql(agent_id, spec["label"], tok_hash, prefix, ids)
        + "\n\nCOMMIT;\n"
    )
    seed_path.write_text(seed)
    token_path.write_text(tok + "\n")
    print(",".join(ids))


if __name__ == "__main__":
    main()
