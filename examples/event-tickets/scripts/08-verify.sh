#!/usr/bin/env bash
# Chain step 8 - Verify: re-run every check that CREATES NOTHING, against the live stack as it stands, and
# prove the backend still does what it says. The rows have changed since the seed (the logic, agent and
# experiment steps wrote and cleaned up), so the row-scope checks compare each audience's API result to the
# database's own truth for that view and rule, not to a fixed list. The builder's MCP tokens are gone (go
# live revoked them), so nothing here needs them: data reads use the audiences' headers and tokens (after
# go live no data template lists admin, so a raw admin read of a served object is 403), system API reads
# use admin headers, and the agent reads use a fresh session (a session only records). Creating checks
# (definitions, races) are evidenced by their committed outputs, not repeated.
. "$(dirname "$0")/lib.sh"
chapter "Verify - re-run the read-only checks"
AUTO="$M/minimal/api/rest/auto/v1/tix/box/pg/$DB"
SYS="$M/minimal/system/api/v1"
IDS="?ps=50&pg=0&oy=id.as&fc=id"
apiids() { printf '%s' "$BODY" | python3 -c 'import json, sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))'; }
dbids() { sql_value "SELECT string_agg(id::text, ' ' ORDER BY id) FROM ($1) q" "$DB"; }

step "1. serve: paging is mandatory, the catalogue serves, a format, the read-only token still reads but cannot write"
as ana fan
req GET "$AUTO/events?ps=3&pg=0&oy=id.as&fc=id" "${FIVE[@]}"; expect "GET .../events as a fan" 200; same "the catalogue ids" "$(apiids)" "1 2 3"
req GET "$AUTO/events" "${FIVE[@]}"; expect "GET .../events without paging" 406
# csv columns do not follow fc order and can change between boots, so check presence, not order
req GET "$AUTO/events?ps=1&pg=0&fc=id,venue&format=csv" "${FIVE[@]}"; expect "GET .../events as csv" 200; has 'venue'; has 'id'
req GET "$AUTO/events?ps=3&pg=0&oy=id.as&fc=id" -H "LB-Access-Token: $(state_get ana_token)"; expect "GET .../events with ana's token" 200; same "the token's ids" "$(apiids)" "1 2 3"
req POST "$AUTO/events" -H "LB-Access-Token: $(state_get ana_token)" -H "Content-Type: application/json" -d '[{"id": null, "organiser_id": "ollie", "name": "x", "venue": "y", "starts_at": "2026-12-20T18:00:00Z", "price_cents": 1}]'
expect "POST .../events with the read-only token" 401

step "2. govern: every audience's API result matches the database's own truth for its view and rule (whatever the rows are now)"
as ana fan;  req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";  expect "GET .../my_orders as ana" 200
same "ana's tickets: API = database" "$(apiids)" "$(dbids "SELECT id FROM my_orders WHERE fan_id = 'ana'")"
as ben fan;  req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";  expect "GET .../my_orders as ben" 200
same "ben's tickets: API = database" "$(apiids)" "$(dbids "SELECT id FROM my_orders WHERE fan_id = 'ben'")"
as gus gate; req GET "$AUTO/gate_tickets$IDS" "${FIVE[@]}"; expect "GET .../gate_tickets as gus" 200
same "gus's gate list: API = database" "$(apiids)" "$(dbids "SELECT id FROM gate_tickets WHERE viewer_id = 'gus'")"
as gia gate; req GET "$AUTO/gate_tickets$IDS" "${FIVE[@]}"; expect "GET .../gate_tickets as gia" 200
same "gia's gate list: API = database" "$(apiids)" "$(dbids "SELECT id FROM gate_tickets WHERE viewer_id = 'gia'")"
as ollie organiser; req GET "$AUTO/organiser_sales$IDS" "${FIVE[@]}"; expect "GET .../organiser_sales as ollie" 200
same "ollie's sales: API = database" "$(apiids)" "$(dbids "SELECT id FROM organiser_sales WHERE organiser_id = 'ollie'")"
as ana fan; req GET "$AUTO/open_seats$IDS" "${FIVE[@]}"; expect "GET .../open_seats as ana" 200
same "on sale: API = database" "$(apiids)" "$(dbids "SELECT id FROM open_seats")"

step "3. govern: the doors still check the role, a token still beats a spoofed header, the two refused rules still refuse, hidden is hidden"
as ana fan;  req GET "$AUTO/gate_tickets$IDS" "${FIVE[@]}";  expect "GET .../gate_tickets as ana (a fan)" 403
as gus gate; req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";     expect "GET .../my_orders as gus (gate)" 403
req GET "$AUTO/my_orders$IDS" -H "LB-Access-Token: $(state_get ana_token)" -H "X-User-Id: ben"
expect "ana's token with a spoofed X-User-Id: ben" 200; same "the token wins" "$(apiids)" "$(dbids "SELECT id FROM my_orders WHERE fan_id = 'ana'")"
req PUT "$SYS/project/table/rls" "${ADMIN[@]}" -d "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_orders\", \"rls_column_name\": \"orders.fan_id\", \"rls_header_key\": \"X-User-Id\"}"
expect "PUT .../rls on a relation column" 400; has 'cannot be used as a scope column'
req PUT "$SYS/project/table/rls" "${ADMIN[@]}" -d "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_orders\", \"rls_column_name\": \"fan_id\", \"rls_header_key\": \"X-Org-Id\"}"
expect "PUT .../rls keyed on X-Org-Id" 400; has 'already has a meaning on every request'
req GET "$AUTO/internal_notes?ps=1&pg=0" "${ADMIN[@]}"; expect "GET .../internal_notes" 412

step "4. logic: the wrong role is refused, bad input is 424 and writes nothing, the app login's limits are the database's"
BEFORE=$(sql_value "SELECT count(*) FROM orders" "$DB")
as gus gate; req POST "$M/minimal/api/rest/v1/tix/box/orders/buy?version=1" "${FIVE[@]}" -d '{"event_id": 1, "seat_no": "A3"}'
expect "POST orders/buy as gus (gate staff)" 403
as ana fan; req POST "$M/minimal/api/rest/v1/tix/box/orders/buy?version=1" "${FIVE[@]}" -d '{"event_id": 1, "seat_no": "A1"}'
expect "POST orders/buy for A1 (already sold)" 424; has 'seat is not open any more'
same "orders unchanged after the refused call" "$(sql_value "SELECT count(*) FROM orders" "$DB")" "$BEFORE"
psql_try box_app "$DB" "UPDATE payments SET amount_cents = 1 WHERE kind = 'payout'"; BODY=$OUT; has "permission denied for table payments"

step "5. agent: its login sees only its views (straight to Postgres), and over MCP it reads its views but not the raw tables"
psql_try agent_care "$DB" "SELECT id FROM agent_orders LIMIT 1"; BODY=$OUT; has "(1 row)"
psql_try agent_care "$DB" "SELECT * FROM internal_notes"; BODY=$OUT; has "permission denied for table internal_notes"
psql_try agent_refund "$DB" "INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'refund', 5000)"; BODY=$OUT; has "a refund above 2000 cents needs a person"
MCP_TOKEN_FILE=$STATE/agent_token; rm -f "$STATE/agent_token.session"
OUT=$(mcp start-session "Care agent" "verify read") ; case $OUT in *session_id*) echo "  ok   the agent can still start a session" ;; *) echo "  FAIL agent start_ai_session"; FAILS=$((FAILS + 1)) ;; esac
mcp_ok "auto_read_rows (agent_orders)" auto_read_rows '{"type": "pg", "schema": "tickets", "table": "agent_orders", "page_size": 1, "page_number": 0}'
mcp_refused "auto_read_rows (orders, a raw table)" auto_read_rows '{"type": "pg", "schema": "tickets", "table": "orders", "page_size": 1, "page_number": 0}'
has 'got [care-agent]'

step "6. go live: the governance sweep holds, the row scopes are present, and the builder left no standing token"
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${ADMIN[@]}"
printf '%s' "$BODY" | python3 -c 'import json,sys; rows=json.load(sys.stdin); bare=[t["table_name"] for t in rows if not t["permission_template_name"]]; print("   box objects:", len(rows), "bare:", bare or "none"); sys.exit(1 if bare else 0)' && echo "  ok   every served object of box has a template" || { echo "  FAIL a box object is bare"; FAILS=$((FAILS + 1)); }
for r in "my_orders fan_id" "gate_tickets viewer_id" "organiser_sales organiser_id"; do
  set -- $r; req GET "$SYS/project/table/rls?db_type=postgres&schema=$DB&table=$1" "${ADMIN[@]}"; expect "rls present ($1)" 200; has "\"rls_column_name\":\"$2\""
done
req GET "$SYS/access/token/all?ps=50&pg=0" "${ADMIN[@]}"; expect "GET .../access/token/all (box)" 200
printf '%s' "$BODY" | python3 -c 'import json,sys; toks=json.load(sys.stdin); bad=[t["name"] for t in toks if not t["expires_at"] or "admin" in t["roles"].split(",") or "builder" in t["roles"].split(",")]; print("   box tokens:", [t["name"] for t in toks], "bad:", bad or "none"); sys.exit(1 if bad else 0)' && echo "  ok   no box token holds admin or builder, all expire" || { echo "  FAIL a box token is too broad"; FAILS=$((FAILS + 1)); }

finish
