#!/usr/bin/env bash
# Chapter 9 - Go live: before real members arrive, check the live system, not what you meant to configure.
# Every object has a template and table governance set on purpose; the objects that hold one person's rows
# are row-scoped; every token is as narrow as its job and expires; the builder leaves no standing door; and
# the audit trail holds the run, read instead of assumed. Two projects: lending (the app) and reminders (the
# agent). On 0.69.2 every table of the database is auto-catalogued in every project (fully locked), so "no
# object without a template" covers the raw tables too - the counts below say so.
. "$(dirname "$0")/lib.sh"
chapter "Chapter 9 - Go live"
SYS="$M/minimal/system/api/v1"
SUP=(-H "X-Org-Id: $ORG" -H "X-Project-Id: reminders" -H "X-Space-Id: $SPACE" -H "X-User-Id: library-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")

objects() {
  printf '%s' "$BODY" | python3 -c '
import json, sys
print("   %-20s %-20s %-22s %-22s %s" % (sys.argv[1], "template", "direct: locked", "agent: locked", "machine: locked"))
rows = json.load(sys.stdin)
for t in sorted(rows, key=lambda t: t["table_name"]):
    print("   %-20s %-20s %-22s %-22s %s" % (t["table_name"], t["permission_template_name"] or "(none)", t["table_locked_ops"] or "-", t["mcp_locked_ops"] or "-", t["m2m_locked_ops"] or "-"))
bare = [t["table_name"] for t in rows if not t["permission_template_name"]]
print("   without a template: %s" % (", ".join(bare) or "none"))
sys.exit(1 if bare or len(rows) != int(sys.argv[2]) else 0)' "$1" "$2"
}

step "1. every table and view, in both projects: which template, and which verbs are open on which channel"
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${ADMIN[@]}"
expect "GET .../project/table/permission/all (lending)" 200
objects lending 10 && echo "  ok   all 10 objects of lending (7 auto-catalogued tables + 3 views) have a template" || { echo "  FAIL an object of lending has no template, or the count is off"; FAILS=$((FAILS + 1)); }
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${SUP[@]}"
expect "GET .../project/table/permission/all (reminders)" 200
objects reminders 9 && echo "  ok   all 9 objects of reminders (7 auto-catalogued tables + 2 agent views) have a template" || { echo "  FAIL an object of reminders has no template, or the count is off"; FAILS=$((FAILS + 1)); }
coverage "governance sweep" "REST (semantic)" "GET /system/api/v1/project/table/permission/all" "the admin's org-wide sweep; list_table_permission_assignments exists per project over MCP"

step "2. the objects that hold one person's rows are row-scoped (lending)"
for r in "my_loans member_id" "branch_loans librarian_id"; do
  set -- $r
  req GET "$SYS/project/table/rls?db_type=postgres&schema=$DB&table=$1" "${ADMIN[@]}"
  expect "GET .../project/table/rls ($1)" 200; has "\"rls_column_name\":\"$2\""
done

step "3. the raw tables are served to nobody, in either project (0.69.2: auto-catalogued and fully locked, 403)"
req GET "$M/minimal/api/rest/auto/v1/lib/lend/pg/$DB/members?ps=1&pg=0" "${ADMIN[@]}"
expect "GET lending .../members" 403; has 'locked for read for every caller'
req GET "$M/minimal/api/rest/auto/v1/lib/rmd/pg/$DB/loans?ps=1&pg=0" "${SUP[@]}"
expect "GET reminders .../loans" 403; has 'locked for read for every caller'

step "4. the builder leaves no standing door: delete its MCP tokens (over MCP, using each project's own session), then a deleted token fails"
MCP_TOKEN_FILE=$STATE/builder_lending_token
LEND_TID=$(printf '%s' "$(mcp call list_access_tokens '{"page_size": 50, "page_number": 0}')" | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]; print(next(t["token_id"] for t in d if t["name"]=="lib-builder"))' 2>/dev/null || true)
RMD_TID=$(MCP_TOKEN_FILE=$STATE/builder_reminders_token; printf '%s' "$(mcp call list_access_tokens '{"page_size": 50, "page_number": 0}')" | python3 -c 'import json,sys; d=json.load(sys.stdin)["result"]; print(next(t["token_id"] for t in d if t["name"]=="lib-builder-rmd"))' 2>/dev/null || true)
MCP_TOKEN_FILE=$STATE/builder_lending_token
[ -n "$LEND_TID" ] && mcp_ok "delete_access_token (builder, lending)" delete_access_token "{\"token_id\": \"$LEND_TID\"}" || { echo "  FAIL could not find the lending builder token"; FAILS=$((FAILS + 1)); }
MCP_TOKEN_FILE=$STATE/builder_reminders_token
[ -n "$RMD_TID" ] && mcp_ok "delete_access_token (builder, reminders)" delete_access_token "{\"token_id\": \"$RMD_TID\"}" || { echo "  FAIL could not find the reminders builder token"; FAILS=$((FAILS + 1)); }
coverage "revoke the builder's tokens" "MCP" "list_access_tokens, delete_access_token" ""
OUT=$(MCP_TOKEN_FILE=$STATE/builder_lending_token mcp call meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}" 2>&1 || true)
case $OUT in *'"isError": true'*|*error*|*nvalid*|*xpired*|*orbidden*) echo "  ok   the deleted lending builder token no longer works" ;; *) echo "  FAIL the deleted token still works: $(printf '%s' "$OUT" | cut -c1-120)"; FAILS=$((FAILS + 1)) ;; esac

step "5. every live token is as narrow as its job, and expires (admin/builder gone; the agent key cr--, the member key read-only)"
tokens() {
  printf '%s' "$BODY" | python3 -c '
import json, sys
toks = json.load(sys.stdin)
for t in toks:
    print("   %-16s %-16s %-16s %-6s %s" % (t["name"], t["owner_id"], t["roles"], t["key_type"], t["expires_at"]))
bad = [t["name"] for t in toks if not t["expires_at"] or ("admin" in t["roles"].split(",")) or ("builder" in t["roles"].split(","))]
print("   tokens without an expiry, or holding admin or builder: %s" % (", ".join(bad) or "none"))
sys.exit(1 if bad else 0)'
}
printf '   %-16s %-16s %-16s %-6s %s\n' name owner roles keys expires
req GET "$SYS/access/token/all?ps=50&pg=0" "${ADMIN[@]}"; expect "GET .../access/token/all (lending)" 200
tokens && echo "  ok   every live token of lending expires and none holds admin or builder" || { echo "  FAIL a lending token has no expiry or holds admin/builder"; FAILS=$((FAILS + 1)); }
req GET "$SYS/access/token/all?ps=50&pg=0" "${SUP[@]}"; expect "GET .../access/token/all (reminders)" 200
tokens && echo "  ok   the agent's token expires and holds no admin or builder" || { echo "  FAIL a reminders token has no expiry or holds admin/builder"; FAILS=$((FAILS + 1)); }

step "6. read the audit trail instead of assuming: the MCP read is refused for the agent, so the trail is read over REST; the agent's session holds its reads, its reminders, the refused calls and every refused escalation"
MCP_TOKEN_FILE=$STATE/agent_token
OUT=$(mcp call read_org_audit_trail '{"page_size": 50, "page_number": 0}' 2>&1 || true)
case $OUT in *'"isError": true'*) echo "  ok   read_org_audit_trail is refused over MCP (as expected)  $(printf '%s' "$OUT" | mask | cut -c1-140)" ;; *) echo "  note read_org_audit_trail over MCP: $(printf '%s' "$OUT" | mask | cut -c1-120)" ;; esac
coverage "read the audit trail" "REST (refused)" "read_org_audit_trail (MCP) -> GET /system/api/v1/audit/logs" "the MCP audit tool is refused for the agent role; the trail is read over REST with admin headers"
req GET "$SYS/audit/logs?ps=300&pg=0" "${SUP[@]}"
expect "GET /minimal/system/api/v1/audit/logs (reminders)" 200
printf '%s' "$BODY" | python3 -c '
import json, sys
rows = [r for r in json.load(sys.stdin) if r.get("user_id") == "lib-reminder" and r.get("session_id")]
if not rows:
    print("   no agent calls on the audit trail"); sys.exit(1)
last = max(rows, key=lambda r: r["start_epoch"])["session_id"]
mine = sorted((r for r in rows if r["session_id"] == last and not r["uri"].endswith(("minimal/mcp/rpc/v1", "ai/v1/conversation"))), key=lambda r: r["start_epoch"])
print("   session %s" % last)
for r in mine:
    print("   %-6s %-3s %s" % (r["method"], r["status_code"], r["uri"].replace("minimal/", "", 1)))
seen = {(r["method"], r["status_code"], r["uri"].rsplit("/", 1)[-1]) for r in mine}
need = {("GET", 200, "agent_overdue_loans"), ("GET", 403, "loans"), ("POST", 201, "record"), ("POST", 424, "record"),
        ("POST", 400, "token"), ("POST", 403, "template"), ("PUT", 401, "lock"), ("PUT", 401, "v1"), ("GET", 403, "export")}
missing = sorted(need - seen)
print("   missing: %s" % (missing or "none"))
sys.exit(0 if not missing else 1)' && echo "  ok   the agent's reads, its reminders, the refused calls, and every refused escalation (key widening 400, new template/definition/export 403, lock/assign/rewrite 401) are all there, under one session" || { echo "  FAIL the audit trail lacks one of the agent's calls"; FAILS=$((FAILS + 1)); }

finish
