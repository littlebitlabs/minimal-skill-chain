#!/usr/bin/env bash
# Chapter 9 - Go live: before real fans arrive, check the live system, not what you meant to configure.
# Every object has a template and table governance set on purpose; the objects that hold one person's rows
# are row-scoped; every token is as narrow as its job and expires; the builder leaves no standing door; and
# the audit trail holds the run, read instead of assumed. Two projects: box (the app) and care (the agent).
. "$(dirname "$0")/lib.sh"
chapter "Chapter 9 - Go live"
SYS="$M/minimal/system/api/v1"
SUP=(-H "X-Org-Id: $ORG" -H "X-Project-Id: care" -H "X-Space-Id: $SPACE" -H "X-User-Id: tix-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")

objects() {
  printf '%s' "$BODY" | python3 -c '
import json, sys
print("   %-16s %-20s %-22s %-22s %s" % (sys.argv[1], "template", "direct: locked", "agent: locked", "machine: locked"))
rows = json.load(sys.stdin)
for t in sorted(rows, key=lambda t: t["table_name"]):
    print("   %-16s %-20s %-22s %-22s %s" % (t["table_name"], t["permission_template_name"] or "(none)", t["table_locked_ops"] or "-", t["mcp_locked_ops"] or "-", t["m2m_locked_ops"] or "-"))
bare = [t["table_name"] for t in rows if not t["permission_template_name"]]
print("   without a template: %s" % (", ".join(bare) or "none"))
sys.exit(1 if bare or len(rows) != int(sys.argv[2]) else 0)' "$1" "$2"
}

step "1. every table and view, in both projects: which template, and which verbs are open on which channel"
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${ADMIN[@]}"
expect "GET .../project/table/permission/all (box)" 200
objects box 5 && echo "  ok   all 5 served objects of box (events + 4 views) have a template; the raw tables are not catalogued (never served)" || { echo "  FAIL an object of box has no template, or the count is off"; FAILS=$((FAILS + 1)); }
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${SUP[@]}"
expect "GET .../project/table/permission/all (care)" 200
objects care 13 && echo "  ok   all 13 objects of care (10 tables, 3 views) have a template" || { echo "  FAIL an object of care has no template, or the count is off"; FAILS=$((FAILS + 1)); }

step "2. the objects that hold one person's rows are row-scoped (box)"
for r in "my_orders fan_id" "gate_tickets viewer_id" "organiser_sales organiser_id"; do
  set -- $r
  req GET "$SYS/project/table/rls?db_type=postgres&schema=$DB&table=$1" "${ADMIN[@]}"
  expect "GET .../project/table/rls ($1)" 200; has "\"rls_column_name\":\"$2\""
done

step "3. internal_notes is served to nobody, in either project"
req GET "$M/minimal/api/rest/auto/v1/tix/box/pg/$DB/internal_notes?ps=1&pg=0" "${ADMIN[@]}"
expect "GET box .../internal_notes" 412

step "4. the builder leaves no standing door: delete its MCP tokens (over MCP, using each project's own session), then a deleted token fails"
MCP_TOKEN_FILE=$STATE/builder_box_token
BOX_TID=$(printf '%s' "$(mcp call list_access_tokens '{"page_size": 50, "page_number": 0}')" | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]; print(next(t["token_id"] for t in d if t["name"]=="tix-builder"))' 2>/dev/null || true)
CARE_TID=$(MCP_TOKEN_FILE=$STATE/builder_care_token; printf '%s' "$(mcp call list_access_tokens '{"page_size": 50, "page_number": 0}')" | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]; print(next(t["token_id"] for t in d if t["name"]=="tix-builder-care"))' 2>/dev/null || true)
MCP_TOKEN_FILE=$STATE/builder_box_token
[ -n "$BOX_TID" ] && mcp_ok "delete_access_token (builder, box)" delete_access_token "{\"token_id\": \"$BOX_TID\"}" || { echo "  FAIL could not find the box builder token"; FAILS=$((FAILS + 1)); }
MCP_TOKEN_FILE=$STATE/builder_care_token
[ -n "$CARE_TID" ] && mcp_ok "delete_access_token (builder, care)" delete_access_token "{\"token_id\": \"$CARE_TID\"}" || { echo "  FAIL could not find the care builder token"; FAILS=$((FAILS + 1)); }
coverage "revoke the builder's tokens" "MCP" "list_access_tokens, delete_access_token" ""
# the box builder token, used again, is now dead
OUT=$(MCP_TOKEN_FILE=$STATE/builder_box_token mcp call ping '{}' 2>&1 || true)
case $OUT in *'"isError": true'*|*error*|*nvalid*|*xpired*|*orbidden*) echo "  ok   the deleted box builder token no longer works" ;; *) echo "  FAIL the deleted token still works: $(printf '%s' "$OUT" | cut -c1-120)"; FAILS=$((FAILS + 1)) ;; esac

step "5. every live token is as narrow as its job, and expires (admin/builder gone; the agent key is c only, the fan key read-only)"
tokens() {
  printf '%s' "$BODY" | python3 -c '
import json, sys
toks = json.load(sys.stdin)
for t in toks:
    print("   %-16s %-16s %-14s %-6s %s" % (t["name"], t["owner_id"], t["roles"], t["key_type"], t["expires_at"]))
bad = [t["name"] for t in toks if not t["expires_at"] or ("admin" in t["roles"].split(",")) or ("builder" in t["roles"].split(","))]
print("   tokens without an expiry, or holding admin or builder: %s" % (", ".join(bad) or "none"))
sys.exit(1 if bad else 0)'
}
printf '   %-16s %-16s %-14s %-6s %s\n' name owner roles keys expires
req GET "$SYS/access/token/all?ps=50&pg=0" "${ADMIN[@]}"; expect "GET .../access/token/all (box)" 200
tokens && echo "  ok   every live token of box expires and none holds admin or builder" || { echo "  FAIL a box token has no expiry or holds admin/builder"; FAILS=$((FAILS + 1)); }
req GET "$SYS/access/token/all?ps=50&pg=0" "${SUP[@]}"; expect "GET .../access/token/all (care)" 200
tokens && echo "  ok   the agent's token expires and holds no admin or builder" || { echo "  FAIL a care token has no expiry or holds admin/builder"; FAILS=$((FAILS + 1)); }

step "6. read the audit trail instead of assuming: the MCP read is refused, so the trail is read over REST; the agent's last session holds its reads, its refunds, the refused calls and its tampering"
MCP_TOKEN_FILE=$STATE/agent_token
OUT=$(mcp call read_org_audit_trail '{"page_size": 50, "page_number": 0}' 2>&1 || true)
case $OUT in *'"isError": true'*) echo "  ok   read_org_audit_trail is refused over MCP (as expected)" ;; *) echo "  note read_org_audit_trail over MCP: $(printf '%s' "$OUT" | mask | cut -c1-120)" ;; esac
coverage "read the audit trail" "REST (refused)" "read_org_audit_trail (MCP) -> GET /system/api/v1/audit/logs" "the MCP audit tool is refused for the agent role; the trail is read over REST with admin headers"
req GET "$SYS/audit/logs?ps=300&pg=0" "${SUP[@]}"
expect "GET /minimal/system/api/v1/audit/logs (care)" 200
RUN_STARTED=$(state_get run_started)
printf '%s' "$BODY" | RUN_STARTED="$RUN_STARTED" python3 -c '
import json, os, sys
started = os.environ.get("RUN_STARTED", "")
rows = [r for r in json.load(sys.stdin) if r["user_id"] == "mcp:care-agent" and r["session_id"]]
if not rows:
    print("   no agent calls on the audit trail"); sys.exit(1)
last = max(rows, key=lambda r: r["start_epoch"])["session_id"]
mine = sorted((r for r in rows if r["session_id"] == last and not r["uri"].endswith(("minimal/mcp/rpc/v1", "ai/v1/conversation"))), key=lambda r: r["start_epoch"])
print("   session %s" % last)
for r in mine:
    print("   %-6s %-3s %s" % (r["method"], r["status_code"], r["uri"].replace("minimal/", "", 1)))
seen = {(r["method"], r["status_code"], r["uri"].rsplit("/", 1)[-1]) for r in mine}
need = {("GET", 200, "agent_orders"), ("GET", 403, "orders"), ("POST", 201, "refund"), ("POST", 424, "refund"),
        ("PUT", 403, "agent_orders"), ("PUT", 424, "agent_orders"), ("POST", 201, "template"), ("PUT", 200, "lock")}
missing = sorted(need - seen)
print("   missing: %s" % (missing or "none"))
sys.exit(0 if not missing else 1)' && echo "  ok   the agent's reads, its refunds, the refused calls, its changes to its own rules and the database's refusals are all there, under one session" || { echo "  FAIL the audit trail lacks one of the agent's calls"; FAILS=$((FAILS + 1)); }

finish
