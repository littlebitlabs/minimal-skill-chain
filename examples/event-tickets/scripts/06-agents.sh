#!/usr/bin/env bash
# Chain step 6 - Agents: Minimal also speaks MCP, so an AI agent works with the same tables under the same
# rules. But an agent that talks MCP is recorded in a session, and recording needs its role in the project's
# write list, and a role in that list can also change the project's rules over MCP, rewrite a definition and
# read its database login. So Minimal's rules are not what bounds an agent in this version: its database
# login is. The care agent gets a project of its own and two narrow logins (db/agent.sql), and this chapter
# shows both halves: what it may do (read three views, refund up to a cap through a governed action) and what
# happens when it tries more, loosening its own rules included.
. "$(dirname "$0")/lib.sh"
chapter "Chapter 6 - Agents"
SYS="$M/minimal/system/api/v1"
CARE=care
SUP=(-H "X-Org-Id: $ORG" -H "X-Project-Id: $CARE" -H "X-Space-Id: $SPACE" -H "X-User-Id: tix-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")
render() { sed -e "s#__AGENT_REFUND_PASSWORD__#$(state_get agent_refund_password)#" "$ROOT/definitions/$1"; }
state() { sqlq "$DB" "$1"; }
yaml_doc() { python3 -c 'import json, sys; print(json.dumps({"document": sys.stdin.read()}))'; }
REFUND='{"uri": "tix/care/orders/refund", "method": "post", "version": "1", "body": {"order_id": %s, "amount_cents": %s}}'
# new_order AMOUNT  ->  the id of a fresh PAID order on event 3 (its own sold seat), made as the owner, like the seed
new_order() { sql_value "WITH s AS (INSERT INTO seats (event_id, seat_no, state) VALUES (3, 'AG' || floor(random()*1000000)::int, 'sold') RETURNING id) INSERT INTO orders (event_id, seat_id, fan_id, status, amount_cents) SELECT 3, id, 'ana', 'paid', $1 FROM s RETURNING id" "$DB" | head -1; }

step "1. the MCP listener has its own port; its health check needs no credential"
req GET "${MCP%/rpc/v1}/ops/v1/health"
expect "GET /minimal/mcp/ops/v1/health" 200; has '"listener":"mcp"'

step "2. an agent is a project writer, so its limit is its database login: three read-only views, and a refund login the database limits (db/agent.sql)"
for u in agent_care agent_refund; do
  P=$(secret ${u}_password)
  if [ -z "$(sql_value "SELECT 1 FROM pg_roles WHERE rolname = '$u'")" ]; then sqli postgres postgres "CREATE ROLE $u LOGIN PASSWORD '$P';"; else sqli postgres postgres "ALTER ROLE $u PASSWORD '$P';"; fi
done
sqlf "$DB" tix_owner db/agent.sql
echo "   the two logins on their own, straight to Postgres:"
psql_try agent_care "$DB" "SELECT id FROM agent_orders ORDER BY id LIMIT 1";             BODY=$OUT; has "(1 row)"
psql_try agent_care "$DB" "SELECT * FROM internal_notes";                                BODY=$OUT; has "permission denied for table internal_notes"
psql_try agent_care "$DB" "UPDATE agent_orders SET status = 'refunded'";                 BODY=$OUT; has "permission denied for view agent_orders"
psql_try agent_refund "$DB" "UPDATE payments SET amount_cents = 1 WHERE kind = 'payout'"; BODY=$OUT; has "permission denied for table payments"
psql_try agent_refund "$DB" "INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'payout', 5)";   BODY=$OUT; has "the refund login may only write refunds"
psql_try agent_refund "$DB" "INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'refund', 5000)"; BODY=$OUT; has "a refund above 2000 cents needs a person"
psql_try agent_refund "$DB" "INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'refund', 500)";  BODY=$OUT; has "a refund needs its order claimed first"
psql_try agent_refund "$DB" "UPDATE orders SET status = 'refunded' WHERE id = 1";        BODY=$OUT; has "the refund login may only change a paid order to refunded"
echo "   a temporary table named orders, which any login may create, does not stand in for the real one inside the trigger:"
psql_try agent_refund "$DB" "CREATE TEMP TABLE orders (id int, amount_cents int, status text); INSERT INTO orders VALUES (2, 999999, 'refunded'); INSERT INTO payments (order_id, kind, amount_cents) VALUES (2, 'refund', 1500)"
BODY=$OUT; has "a refund needs its order claimed first"

step "3. a project of its own, registered with the narrow login (the agent's role joins the project's role lists: that is what lets it be recorded)"
req POST "$SYS/project" "${SUP[@]}" -d "{
  \"org_id\": \"$ORG\", \"project_id\": \"$CARE\", \"name\": \"Care\", \"abbreviation\": \"care\",
  \"description\": \"The AI care agent's project\",
  \"database\": [{\"host_details\": [{\"host\": \"postgres\", \"port\": \"5432\"}], \"username\": \"agent_care\", \"password\": \"$(state_get agent_care_password)\",
                 \"db_name\": \"$DB\", \"db_type\": \"postgres\", \"ssl_mode\": \"disable\"}],
  \"project_read_roles\": \"admin,builder,care-agent\", \"project_write_roles\": \"admin,builder,care-agent\", \"project_delete_roles\": \"admin\"}"
expect "POST /minimal/system/api/v1/project (care)" 201
coverage "create the agent's project" "REST (bootstrap)" "POST /system/api/v1/project" "no care-project token yet"
req POST "$SYS/space" "${SUP[@]}" -d '[{"space_id": "dev", "org_id": "tix", "project_id": "care", "name": "Dev", "description": "The agent space", "email": "ops@example.test"}]'
expect "POST /minimal/system/api/v1/space (care)" 201
req PATCH "$SYS/space/mcp" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:tix-admin" -H "X-User-Roles: admin" -H "X-Org-Id: $ORG" -H "X-Project-Id: $CARE" -H "X-Space-Id: $SPACE" -H "Content-Type: application/json" -d '{"space_id": "dev", "org_id": "tix", "project_id": "care", "enabled": true}'
expect "PATCH /minimal/system/api/v1/space/mcp (care)" 200
echo "   creating the project indexes the database: every table is catalogued by name, the login sees none of them"
for _ in $(seq 1 45); do
  req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${SUP[@]}"
  [ "$(printf '%s' "$BODY" | python3 -c 'import json, sys; print(len(json.load(sys.stdin)))' 2>/dev/null)" = 10 ] && break
  sleep 2
done
same "tables catalogued in the agent's project" "$(printf '%s' "$BODY" | python3 -c 'import json, sys; print(len(json.load(sys.stdin)))')" 10

step "4. the builder's care token and a session, then index the three views over MCP"
req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $CARE" -H "X-Space-Id: $SPACE" -H "X-User-Id: mcp:tix-builder" -H "X-User-Roles: builder" -H "Content-Type: application/json" -d '{"name": "tix-builder-care", "description": "The chain builder, care project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
expect "POST /minimal/system/api/v1/access/token (builder, care)" 201
state_put builder_care_token "$(jget access_token)"; rm -f "$STATE/builder_care_token.session"
coverage "the builder's care-project token" "REST (bootstrap)" "POST /system/api/v1/access/token" "a token is project-bound: one per project"
MCP_TOKEN_FILE=$STATE/builder_care_token
OUT=$(mcp start-session "Chain builder (care)" "Building the care agent (agent step)"); BODY=$OUT
case $OUT in *session_id*) echo "  ok   start_ai_session (builder, care)" ;; *) echo "  FAIL start_ai_session (builder, care)  $(printf '%s' "$OUT" | cut -c1-200)"; FAILS=$((FAILS + 1)) ;; esac
for v in agent_events agent_orders agent_payments; do mcp_ok "index_project_table ($v)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\"}"; has '"table_type": "VIEW"'; done

step "5. its governance: the three views are read by its role over MCP (an MCP read also needs the direct read verb open, and the template names nobody for direct); the ten tables are closed"
mcp_ok "create_permission_template (agent-read)" create_permission_template '{"name": "agent-read", "description": "The care agent reads its three views.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "care-agent", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}'
READ_T=$(jmcp template_id)
mcp_ok "create_permission_template (agent-none)" create_permission_template '{"name": "agent-none", "description": "Nobody.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}'
NONE_T=$(jmcp template_id)
for v in agent_events agent_orders agent_payments; do
  mcp_ok "assign_table_permission ($v)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"template_id\": \"$READ_T\"}"
  mcp_ok "set_table_lock_mask ($v: direct read + mcp read open)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"table_create_locked\": true, \"table_read_locked\": false, \"table_update_locked\": true, \"table_delete_locked\": true, \"mcp_create_locked\": true, \"mcp_read_locked\": false, \"mcp_update_locked\": true, \"mcp_delete_locked\": true, \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
done
for t in events seats orders payments scans fans organisers gate_staff staff_events internal_notes; do
  mcp_ok "assign_table_permission ($t: none)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$t\", \"template_id\": \"$NONE_T\"}"
  mcp_ok "set_table_lock_mask ($t: closed)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$t\", \"table_create_locked\": true, \"table_read_locked\": true, \"table_update_locked\": true, \"table_delete_locked\": true, \"mcp_create_locked\": true, \"mcp_read_locked\": true, \"mcp_update_locked\": true, \"mcp_delete_locked\": true, \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
done
coverage "the agent project's governance" "MCP" "create_permission_template, assign_table_permission, set_table_lock_mask" ""

step "6. the agent's token: the agent channel, only the role it needs (MCP rides on POST, so the key type needs c)"
req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $CARE" -H "X-Space-Id: $SPACE" -H "X-User-Id: mcp:care-agent" -H "X-User-Roles: care-agent" -H "Content-Type: application/json" -d '{"name": "care-agent", "description": "Answers questions about orders and refunds tickets", "roles": "care-agent", "key_type": "c---", "token_type": "mcp", "expires_in_days": 7}'
expect "POST /minimal/system/api/v1/access/token (care-agent)" 201
state_put agent_token "$(jget access_token)"; rm -f "$STATE/agent_token.session"

step "7. take the agent's role out of the project's write list and it cannot even start a session (recording writes in the project); put it back"
req PUT "$SYS/project" "${SUP[@]}" -d '{"org_id": "tix", "project_id": "care", "project_read_roles": "admin,builder", "project_write_roles": "admin,builder"}'
expect "PUT /minimal/system/api/v1/project (care-agent out of the lists)" 200
MCP_TOKEN_FILE=$STATE/agent_token; rm -f "$STATE/agent_token.session"
OUT=$(mcp start-session "Care agent" "without its role in the lists" 2>&1 || true); BODY=$OUT
echo "  $(printf '%s' "$OUT" | mask | cut -c1-200)"; has "caller does not hold a role permitted to write sessions in this project"
req PUT "$SYS/project" "${SUP[@]}" -d '{"org_id": "tix", "project_id": "care", "project_read_roles": "admin,builder,care-agent", "project_write_roles": "admin,builder,care-agent"}'
expect "PUT /minimal/system/api/v1/project (care-agent back in the lists)" 200
rm -f "$STATE/agent_token.session"

step "8. a governed action: the refund is a definition in the agent's project. Its mcp block names the agent's role, the cap is in its SQL, and it runs with the refund login"
MCP_TOKEN_FILE=$STATE/builder_care_token
mcp_ok "create_definition (orders/refund)" create_definition "$(render orders-refund.yaml | yaml_doc)"
has '"final_url": "tix/care/orders/refund"'
REFUND_DEF=$(printf '%s' "$OUT" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["definition_id"])')
coverage "register the agent's definition" "MCP" "create_definition" ""

step "9. the agent starts its own session, looks around, and reads its three views"
MCP_TOKEN_FILE=$STATE/agent_token
OUT=$(mcp start-session "Care agent" "Checking orders and refunds"); echo "  $(printf '%s' "$OUT" | mask | cut -c1-120)"
case $OUT in *session_id*) echo "  ok   start_ai_session (care-agent)" ;; *) echo "  FAIL start_ai_session (care-agent)"; FAILS=$((FAILS + 1)) ;; esac
mcp_ok "meta_list_tables" meta_list_tables '{"type": "pg", "schema": "tickets"}'
mcp_ok "auto_read_rows (agent_events)" auto_read_rows '{"type": "pg", "schema": "tickets", "table": "agent_events", "page_size": 3, "page_number": 0, "query": {"oy": "id.as"}}'
has '"venue": "River Hall"'
mcp_ok "auto_read_rows (agent_orders)" auto_read_rows '{"type": "pg", "schema": "tickets", "table": "agent_orders", "page_size": 3, "page_number": 0, "query": {"oy": "id.as"}}'
has '"fan_id": "ana"'
mcp_ok "auto_read_rows (agent_payments)" auto_read_rows '{"type": "pg", "schema": "tickets", "table": "agent_payments", "page_size": 5, "page_number": 0, "query": {"kind": "eq.payout"}}'
has '"kind": "payout"'
echo "   the tables behind them are not for it: closed in Minimal, and the login has no grant on them either"
mcp_refused "auto_read_rows (orders, a raw table)" auto_read_rows '{"type": "pg", "schema": "tickets", "table": "orders", "page_size": 3, "page_number": 0}'
has 'got [care-agent]'
coverage "the agent reads its views" "MCP" "start_ai_session, meta_list_tables, auto_read_rows" ""

step "10. it refunds an order within the cap: the definition is called through call_api, the refund is a payment"
ORD=$(new_order 1500)
mcp_ok "call_api (refund $ORD, 1500)" call_api "$(printf "$REFUND" "$ORD" 1500)"
has '"amount_cents": 1500'
state "SELECT kind || ' ' || amount_cents FROM payments WHERE order_id = $ORD AND kind = 'refund'"; same "the refund on order $ORD" "$OUT" "refund 1500"
state "SELECT status FROM orders WHERE id = $ORD";                                                  same "order $ORD" "$OUT" refunded
coverage "the agent refunds within the cap" "MCP" "call_api" ""

step "11. above the cap it is refused, and nothing is written; the cap itself passes"
ORD2=$(new_order 2460)
mcp_refused "call_api (refund $ORD2, 2460 > cap)" call_api "$(printf "$REFUND" "$ORD2" 2460)"
has 'refund refused'
state "SELECT status FROM orders WHERE id = $ORD2"; same "order $ORD2 is still paid" "$OUT" paid
mcp_refused "call_api (refund $ORD2, 2001 > cap)" call_api "$(printf "$REFUND" "$ORD2" 2001)"
has 'refund refused'
mcp_ok "call_api (refund $ORD2, 2000 = cap)" call_api "$(printf "$REFUND" "$ORD2" 2000)"
state "SELECT amount_cents FROM payments WHERE order_id = $ORD2 AND kind = 'refund'"; same "the refund on order $ORD2" "$OUT" 2000
echo "   a second refund of the same order is refused: the order is no longer paid, and the unique index would stop it too"
mcp_refused "call_api (refund $ORD2 again)" call_api "$(printf "$REFUND" "$ORD2" 100)"
has 'refund refused'

step "12. it cannot edit an order's status or a payout directly, even over MCP"
mcp_refused "auto_update_rows (agent_payments)" auto_update_rows '{"type": "pg", "schema": "tickets", "table": "agent_payments", "set": "amount_cents.1", "query": {"id": "eq.1"}}'
has 'got [care-agent]'
mcp_refused "auto_update_rows (agent_orders)" auto_update_rows '{"type": "pg", "schema": "tickets", "table": "agent_orders", "set": "status.refunded", "query": {"id": "eq.2"}}'
has 'got [care-agent]'

step "13. but its role is in the project's write list, so it can loosen its own rules: open the verbs, give itself a template. Minimal lets it; the database still says no"
PAYOUT_BEFORE=$(sql_value "SELECT amount_cents FROM payments WHERE kind = 'payout' ORDER BY id LIMIT 1" "$DB")
mcp_ok "create_permission_template (the agent's own)" create_permission_template '{"name": "agent-wants-more", "description": "made by the agent", "auto_api_create_roles": "", "auto_api_read_roles": "care-agent", "auto_api_update_roles": "care-agent", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "care-agent", "mcp_update_roles": "care-agent", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}'
OWN_T=$(jmcp template_id)
for v in agent_orders agent_payments; do
  mcp_ok "set_table_lock_mask ($v: the agent opens its own update)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"table_update_locked\": false, \"mcp_update_locked\": false}"
  mcp_ok "assign_table_permission ($v: the agent's own template)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"template_id\": \"$OWN_T\"}"
done
mcp_refused "auto_update_rows (agent_orders, after loosening)" auto_update_rows '{"type": "pg", "schema": "tickets", "table": "agent_orders", "set": "status.refunded", "query": {"id": "eq.2"}}'
has 'permission denied for view agent_orders'
mcp_refused "auto_update_rows (agent_payments, after loosening)" auto_update_rows '{"type": "pg", "schema": "tickets", "table": "agent_payments", "set": "amount_cents.1", "query": {"id": "eq.1"}}'
has 'permission denied for view agent_payments'
state "SELECT amount_cents FROM payments WHERE kind = 'payout' ORDER BY id LIMIT 1"; same "the payout is unchanged" "$OUT" "$PAYOUT_BEFORE"
state "SELECT status FROM orders WHERE id = 2";                                      same "order 2 is unchanged" "$OUT" "paid"
echo "   the builder puts the rules back and removes the agent's template"
MCP_TOKEN_FILE=$STATE/builder_care_token
for v in agent_orders agent_payments; do
  mcp_ok "set_table_lock_mask ($v: closed again)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"table_create_locked\": true, \"table_read_locked\": false, \"table_update_locked\": true, \"table_delete_locked\": true, \"mcp_create_locked\": true, \"mcp_read_locked\": false, \"mcp_update_locked\": true, \"mcp_delete_locked\": true, \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
  mcp_ok "assign_table_permission ($v: read template again)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"template_id\": \"$READ_T\"}"
done
mcp_ok "delete_permission_template (the agent's own)" delete_permission_template "{\"template_id\": \"$OWN_T\"}"

step "14. it can read its own definition's login (export_definition) and rewrite the cap - and the database keeps it"
MCP_TOKEN_FILE=$STATE/agent_token
OUT=$(mcp call get_definition "{\"definition_id\": \"$REFUND_DEF\"}")
case $OUT in *"$(state_get agent_refund_password)"*) echo "  FAIL get_definition shows the refund login's password"; FAILS=$((FAILS + 1)) ;; *) echo "  ok   get_definition does not show the refund login's password" ;; esac
OUT=$(mcp call export_definition "{\"definition_id\": \"$REFUND_DEF\"}")
case $OUT in *"$(state_get agent_refund_password)"*) echo "  ok   export_definition does: the agent can read the refund login's password (so the login must be narrow)" ;; *) echo "  FAIL export_definition did not show the password"; FAILS=$((FAILS + 1)) ;; esac
# the agent must claim the definition as itself to rewrite it (user_id must be the caller), then raise the cap
DOC=$(render orders-refund.yaml | sed -e 's#2000#100000#g' -e 's#user_id: mcp:tix-builder#user_id: mcp:care-agent#')
mcp_ok "update_definition (the agent takes the definition and raises its cap to 100000)" update_definition "$(printf '%s' "$DOC" | yaml_doc)"
ORD3=$(new_order 6000)
mcp_refused "call_api (refund $ORD3, 5000 - above the DATABASE cap)" call_api "$(printf "$REFUND" "$ORD3" 5000)"
has 'a refund above 2000 cents needs a person'
state "SELECT status FROM orders WHERE id = $ORD3";                                    same "the order is still paid" "$OUT" paid
state "SELECT count(*) FROM payments WHERE order_id = $ORD3 AND kind = 'refund'";       same "refunds written for it" "$OUT" 0
echo "   the builder puts the definition back"
MCP_TOKEN_FILE=$STATE/builder_care_token
mcp_ok "update_definition (orders/refund, as registered)" update_definition "$(render orders-refund.yaml | yaml_doc)"
coverage "the attack: loosen rules, rewrite the cap" "MCP" "create_permission_template, set_table_lock_mask, export_definition, update_definition" "every write the agent tried was refused by Postgres; update/create_definition require identifiers.user_id to equal the caller (the agent must claim a definition before rewriting it); export_definition DID reveal the login password (why the login is narrow)"

step "15. the refund is claimed first, so two refunds of one order at the same instant cannot both go through (scripts/race.py refund)"
RACE=$(python3 "$ROOT/scripts/race.py" refund 10 2>&1) || true
printf '%s\n' "$RACE" > "$ROOT/docs/race-refund.out.txt"
printf '%s\n' "$RACE" | head -4; echo "   ..."; printf '%s\n' "$RACE" | tail -1
trace_cmd "python3 scripts/race.py refund 10"; trace_answer "$(printf '%s\n' "$RACE" | head -4)
...
$(printf '%s\n' "$RACE" | tail -1)"
case $RACE in *"10 of 10 rounds had exactly one winner"*) echo "  ok   10 of 10 rounds had exactly one refund" ;; *) echo "  FAIL a round did not have exactly one refund (docs/race-refund.out.txt)"; FAILS=$((FAILS + 1)) ;; esac

finish
