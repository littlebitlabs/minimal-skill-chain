#!/usr/bin/env bash
# Chain step 8 - Verify: re-run every check that CREATES NOTHING, against the live stack as it stands, and
# prove the backend still does what it says. The rows have changed since the seed (the logic, agent and
# experiment steps wrote and cleaned up), so the row-scope checks compare each audience's API result to the
# database's own truth for that view and rule, not to a fixed list. The builder's MCP tokens are gone (go
# live revoked them), so nothing here needs them: data reads use the audiences' headers and tokens, system
# API reads use admin headers, and the agent reads use a fresh session (a session only records). Creating
# checks (definitions, races) are evidenced by their committed outputs, not repeated.
. "$(dirname "$0")/lib.sh"
chapter "Verify - re-run the read-only checks"
AUTO="$M/minimal/api/rest/auto/v1/lib/lend/pg/$DB"
SYS="$M/minimal/system/api/v1"
IDS="?ps=50&pg=0&oy=id.as&fc=id"
apiids() { printf '%s' "$BODY" | python3 -c 'import json, sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))'; }
dbids() { sql_value "SELECT string_agg(id::text, ' ' ORDER BY id) FROM ($1) q" "$DB"; }

step "1. serve: paging is mandatory, the catalogue serves, a format, the read-only token still reads but cannot write"
as mia member
req GET "$AUTO/books?ps=3&pg=0&oy=id.as&fc=id" "${FIVE[@]}"; expect "GET .../books as a member" 200; same "the catalogue ids" "$(apiids)" "1 2 3"
req GET "$AUTO/books" "${FIVE[@]}"; expect "GET .../books without paging" 406
# csv columns do not follow fc order and can change between boots, so check presence, not order
req GET "$AUTO/books?ps=1&pg=0&fc=id,title&format=csv" "${FIVE[@]}"; expect "GET .../books as csv" 200; has 'title'; has 'id'
req GET "$AUTO/books?ps=3&pg=0&oy=id.as&fc=id" -H "LB-Access-Token: $(state_get mia_token)"; expect "GET .../books with mia's token" 200; same "the token's ids" "$(apiids)" "1 2 3"
req POST "$AUTO/books" -H "LB-Access-Token: $(state_get mia_token)" -H "Content-Type: application/json" -d '[{"id": null, "title": "x", "author": "y", "isbn": "0"}]'
expect "POST .../books with the read-only token" 401

step "2. govern: every audience's API result matches the database's own truth for its view and rule (whatever the rows are now)"
as mia member;  req GET "$AUTO/my_loans$IDS" "${FIVE[@]}";  expect "GET .../my_loans as mia" 200
same "mia's loans: API = database" "$(apiids)" "$(dbids "SELECT id FROM my_loans WHERE member_id = 'mia'")"
as max member;  req GET "$AUTO/my_loans$IDS" "${FIVE[@]}";  expect "GET .../my_loans as max" 200
same "max's loans: API = database" "$(apiids)" "$(dbids "SELECT id FROM my_loans WHERE member_id = 'max'")"
as lena librarian; req GET "$AUTO/branch_loans$IDS" "${FIVE[@]}"; expect "GET .../branch_loans as lena" 200
same "lena's branch: API = database" "$(apiids)" "$(dbids "SELECT id FROM branch_loans WHERE librarian_id = 'lena'")"
as liam librarian; req GET "$AUTO/branch_loans$IDS" "${FIVE[@]}"; expect "GET .../branch_loans as liam" 200
same "liam's branch: API = database" "$(apiids)" "$(dbids "SELECT id FROM branch_loans WHERE librarian_id = 'liam'")"
as mia member; req GET "$AUTO/available_copies$IDS" "${FIVE[@]}"; expect "GET .../available_copies as mia" 200
same "the open shelves: API = database" "$(apiids)" "$(dbids "SELECT id FROM available_copies")"

step "3. govern: the doors still check the role, a token still beats a spoofed header, the two refused rules still refuse, hidden is hidden"
as mia member;  req GET "$AUTO/branch_loans$IDS" "${FIVE[@]}";  expect "GET .../branch_loans as mia (a member)" 403
as lena librarian; req GET "$AUTO/my_loans$IDS" "${FIVE[@]}";   expect "GET .../my_loans as lena (a librarian)" 403
req GET "$AUTO/my_loans$IDS" -H "LB-Access-Token: $(state_get mia_token)" -H "X-User-Id: max"
expect "mia's token with a spoofed X-User-Id: max" 200; same "the token wins" "$(apiids)" "$(dbids "SELECT id FROM my_loans WHERE member_id = 'mia'")"
req PUT "$SYS/project/table/rls" "${ADMIN[@]}" -d "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_loans\", \"rls_column_name\": \"loans.member_id\", \"rls_header_key\": \"X-User-Id\"}"
expect "PUT .../rls on a relation column" 400; has 'cannot be used as a scope column'
req PUT "$SYS/project/table/rls" "${ADMIN[@]}" -d "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_loans\", \"rls_column_name\": \"member_id\", \"rls_header_key\": \"X-Org-Id\"}"
expect "PUT .../rls keyed on X-Org-Id" 400; has 'already has a meaning on every request'
# DIVERGENCE from 0.62.13: a hidden table is auto-catalogued and fully locked (403), no longer uncatalogued (412)
req GET "$AUTO/members?ps=1&pg=0" "${ADMIN[@]}"; expect "GET .../members (hidden: fully locked)" 403; has 'locked for read for every caller'

step "4. logic: the wrong role is refused, bad input is 424 and writes nothing, the app login's limits are the database's"
BEFORE=$(sql_value "SELECT count(*) FROM loans" "$DB")
as lena librarian; req POST "$M/minimal/api/rest/v1/lib/lend/loans/borrow?version=1" "${FIVE[@]}" -d '{"copy_id": 5}'
expect "POST loans/borrow as lena (a librarian)" 403
as mia member; req POST "$M/minimal/api/rest/v1/lib/lend/loans/borrow?version=1" "${FIVE[@]}" -d '{"copy_id": 3}'
expect "POST loans/borrow for copy 3 (already out)" 424; has 'copy is not available'
same "loans unchanged after the refused call" "$(sql_value "SELECT count(*) FROM loans" "$DB")" "$BEFORE"
psql_try lib_app "$DB" "SELECT * FROM members"; BODY=$OUT; has "permission denied for table members"

step "5. agent: its login sees only its views (straight to Postgres), and over MCP it reads its views but not the raw tables"
psql_try lib_agent_read "$DB" "SELECT id FROM agent_overdue_loans LIMIT 1"; BODY=$OUT; has "(1 row)"
psql_try lib_agent_read "$DB" "SELECT * FROM members"; BODY=$OUT; has "permission denied for table members"
psql_try lib_agent_act "$DB" "INSERT INTO reminders (loan_id, recorded_by) VALUES (2, 'lib_agent_act')"; BODY=$OUT; has "a reminder is only for an overdue open loan"
psql_try lib_agent_act "$DB" "SELECT 'beyond=' || count(*) FROM loans WHERE NOT (status = 'out' AND due_date < now())"; BODY=$OUT; has "beyond=0"
MCP_TOKEN_FILE=$STATE/agent_token; rm -f "$STATE/agent_token.session"
OUT=$(mcp start-session "Reminder agent" "verify read") ; case $OUT in *session_id*) echo "  ok   the agent can still start a session" ;; *) echo "  FAIL agent start_ai_session"; FAILS=$((FAILS + 1)) ;; esac
mcp_ok "auto_read_rows (agent_overdue_loans)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_overdue_loans\", \"page_size\": 1, \"page_number\": 0}"
mcp_refused "auto_read_rows (loans, a raw table)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"loans\", \"page_size\": 1, \"page_number\": 0}"
has 'locked for read for every caller'

step "6. go live: the governance sweep holds, the row scopes are present, and the builder left no standing token"
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${ADMIN[@]}"
printf '%s' "$BODY" | python3 -c 'import json,sys; rows=json.load(sys.stdin); bare=[t["table_name"] for t in rows if not t["permission_template_name"]]; print("   lending objects:", len(rows), "bare:", bare or "none"); sys.exit(1 if bare else 0)' && echo "  ok   every object of lending has a template" || { echo "  FAIL a lending object is bare"; FAILS=$((FAILS + 1)); }
for r in "my_loans member_id" "branch_loans librarian_id"; do
  set -- $r; req GET "$SYS/project/table/rls?db_type=postgres&schema=$DB&table=$1" "${ADMIN[@]}"; expect "rls present ($1)" 200; has "\"rls_column_name\":\"$2\""
done
req GET "$SYS/access/token/all?ps=50&pg=0" "${ADMIN[@]}"; expect "GET .../access/token/all (lending)" 200
printf '%s' "$BODY" | python3 -c 'import json,sys; toks=json.load(sys.stdin); bad=[t["name"] for t in toks if not t["expires_at"] or "admin" in t["roles"].split(",") or "builder" in t["roles"].split(",")]; print("   lending tokens:", [t["name"] for t in toks], "bad:", bad or "none"); sys.exit(1 if bad else 0)' && echo "  ok   no lending token holds admin or builder, all expire" || { echo "  FAIL a lending token is too broad"; FAILS=$((FAILS + 1)); }
OUT=$(MCP_TOKEN_FILE=$STATE/builder_lending_token mcp call meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}" 2>&1 || true)
case $OUT in *'"isError": true'*|*error*|*nvalid*|*xpired*|*orbidden*) echo "  ok   the builder's deleted lending token stays dead" ;; *) echo "  FAIL the deleted builder token still works"; FAILS=$((FAILS + 1)) ;; esac

finish
