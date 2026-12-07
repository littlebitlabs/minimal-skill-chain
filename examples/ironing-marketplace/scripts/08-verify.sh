#!/usr/bin/env bash
# Chain step 8 - Verify: every check that CREATES NOTHING, against the live stack as it stands. Rows have changed
# since the seed, so each audience's API result is compared to the database's own truth for its view and rule.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/forms.sh"
chapter "Verify - re-run the read-only checks"
SYS="$M/minimal/system/api/v1"
IDS="?ps=100&pg=0&oy=id.as&fc=id"
apiids() { printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(sorted(str(r["id"]) for r in json.load(sys.stdin))))'; }
dbids() { sql_value "SELECT id::text FROM $1 WHERE $2 = '$3'" "$DB" | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'; }
# truth WHO ROLE OBJECT RULE_COLUMN
truth() { as "$1" "$2"; req GET "$AUTO/$3$IDS" "${FIVE[@]}"; expect "GET .../$3 as $1" 200; same "$1 in $3: API = database" "$(apiids)" "$(dbids "$3" "$4" "$1")"; }

step "1. serve: paging is mandatory, a format, the read-only token reads but cannot write"
as cara customer
req GET "$AUTO/settings?ps=1&pg=0" "${FIVE[@]}"; expect "GET .../settings" 200
req GET "$AUTO/settings" "${FIVE[@]}"; expect "without paging" 406
req GET "$AUTO/settings?ps=1&pg=0&fc=id,timezone&format=csv" "${FIVE[@]}"; expect "as csv" 200; has 'timezone'
req GET "$AUTO/settings?ps=1&pg=0&fc=id" -H "LB-Access-Token: $(state_get cara_token)"; expect "with cara's token" 200
req POST "$AUTO/settings" -H "LB-Access-Token: $(state_get cara_token)" -H "Content-Type: application/json" -d '[{"id": 2}]'
expect "POST with the read-only token" 401

step "2. govern: every audience gets exactly its rows"
truth cara customer customers id
truth cara customer my_orders customer_id
truth carl customer my_orders customer_id
truth cara customer providers_near_me customer_id
truth cleo customer providers_near_me customer_id
truth pia provider providers id
truth pia provider open_requests provider_id
truth paul provider open_requests provider_id
truth paul provider provider_jobs provider_id
truth priya provider provider_jobs provider_id

step "3. govern: roles at every door, a token beats a spoofed header, the refused rules, hidden tables"
as cara customer; req GET "$AUTO/open_requests$IDS" "${FIVE[@]}"; expect "a customer reading open_requests" 403
as pia provider;  req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";     expect "a provider reading my_orders" 403
req GET "$AUTO/my_orders$IDS" -H "LB-Access-Token: $(state_get cara_token)" -H "X-User-Id: carl"
expect "cara's token with a spoofed X-User-Id: carl" 200; same "the token wins" "$(apiids)" "$(dbids my_orders customer_id cara)"
req PUT "$SYS/project/table/rls" "${ADMIN[@]}" -d "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_orders\", \"rls_column_name\": \"orders.customer_id\", \"rls_header_key\": \"X-User-Id\"}"
expect "a rule on a relation column" 400; has 'cannot be used as a scope column'
req PUT "$SYS/project/table/rls" "${ADMIN[@]}" -d "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_orders\", \"rls_column_name\": \"customer_id\", \"rls_header_key\": \"X-Org-Id\"}"
expect "a rule keyed on X-Org-Id" 400; has 'already has a meaning on every request'
req GET "$AUTO/orders?ps=1&pg=0" "${ADMIN[@]}"; expect "GET .../orders (hidden)" 403; has 'locked for read for every caller'

step "4. logic: wrong role 403, bad input 424 and nothing written, the app login's limits"
BEFORE=$(sql_value "SELECT count(*) FROM orders" "$DB")
act pia provider orders/request '{"piece_count": 1, "price_cap": 10}'; expect "a provider asking for a pickup" 403
act cara customer orders/request '{"piece_count": 0, "price_cap": 15}'; expect "a request for zero pieces" 424
same "orders unchanged" "$(sql_value "SELECT count(*) FROM orders" "$DB")" "$BEFORE"
psql_try iron_app "$DB" "DELETE FROM orders"; BODY=$OUT; has "permission denied for table orders"

step "5. agent: its logins and its MCP reads"
psql_try iron_agent_read "$DB" "SELECT id FROM agent_overdue_orders LIMIT 1"; BODY=$OUT; has "(1 row)"
psql_try iron_agent_read "$DB" "SELECT * FROM customers"; BODY=$OUT; has "permission denied for table customers"
psql_try iron_agent_act "$DB" "INSERT INTO reminders (order_id, recorded_by) VALUES (6, 'x')"; BODY=$OUT; has "a reminder is only for an overdue, undelivered order"
psql_try iron_agent_act "$DB" "SELECT 'beyond=' || count(*) FROM orders WHERE id = 6"; BODY=$OUT; has "beyond=0"
MCP_TOKEN_FILE=$STATE/agent_token; rm -f "$MCP_TOKEN_FILE.session"
OUT=$(mcp start-session "Reminder agent" "verify read"); case $OUT in *session_id*) echo "  ok   the agent can start a session" ;; *) echo "  FAIL agent start_ai_session"; FAILS=$((FAILS + 1)) ;; esac
mcp_ok "auto_read_rows (agent_overdue_orders)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_overdue_orders\", \"page_size\": 1, \"page_number\": 0}"
mcp_refused "auto_read_rows (orders)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"orders\", \"page_size\": 1, \"page_number\": 0}"

step "6. go live: every object templated, row rules present, no builder token left"
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${ADMIN[@]}"
printf '%s' "$BODY" | python3 -c 'import json,sys; rows=json.load(sys.stdin); bare=[t["table_name"] for t in rows if not t["permission_template_name"]]; print("   objects:", len(rows), "bare:", bare or "none"); sys.exit(1 if bare else 0)' && echo "  ok   every object has a template" || { echo "  FAIL an object is bare"; FAILS=$((FAILS + 1)); }
for r in "customers id" "providers id" "providers_near_me customer_id" "my_orders customer_id" "open_requests provider_id" "provider_jobs provider_id"; do
  set -- $r; req GET "$SYS/project/table/rls?db_type=postgres&schema=$DB&table=$1" "${ADMIN[@]}"; expect "rule present ($1)" 200; has "\"rls_column_name\":\"$2\""
done
req GET "$SYS/access/token/all?ps=50&pg=0" "${ADMIN[@]}"; expect "the token list" 200
printf '%s' "$BODY" | python3 -c 'import json,sys; toks=json.load(sys.stdin); bad=[t["name"] for t in toks if not t["expires_at"] or set(t["roles"].split(",")) & {"admin","builder"}]; print("   tokens:", [t["name"] for t in toks], "bad:", bad or "none"); sys.exit(1 if bad else 0)' && echo "  ok   no token holds admin or builder, all expire" || { echo "  FAIL a token is too broad"; FAILS=$((FAILS + 1)); }
OUT=$(MCP_TOKEN_FILE=$STATE/builder_marketplace_token mcp call meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}" 2>&1 || true)
case $OUT in *'"isError": true'*|*error*|*nvalid*|*xpired*) echo "  ok   the builder's deleted token stays dead" ;; *) echo "  FAIL the deleted builder token still works"; FAILS=$((FAILS + 1)) ;; esac

finish
