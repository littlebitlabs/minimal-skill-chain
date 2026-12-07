#!/usr/bin/env bash
# Chain step 6 - the AI agent over MCP: overdue-delivery reminders. It is bounded by its database login,
# never by rules it can rewrite. A project of its own, two narrow logins (db/agent.sql), one governed action.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/forms.sh"
chapter "Chapter 6 - Agents"
SYS="$M/minimal/system/api/v1"
RMD=reminders
SUP=(-H "X-Org-Id: $ORG" -H "X-Project-Id: $RMD" -H "X-Space-Id: $SPACE" -H "X-User-Id: ironing-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")
state() { sqlq "$DB" "$1"; }
REMIND='{"uri": "iron/rmd/reminders/record", "method": "post", "version": "1", "body": {"order_id": %s}}'
# seeded: orders 4 and 7 are overdue, order 6 is picked up and not due yet
LATE=4 LATE2=7 ONTIME=6

step "1. the MCP listener has its own port; its health check needs no credential"
req GET "${MCP%/rpc/v1}/ops/v1/health"
expect "GET /minimal/mcp/ops/v1/health" 200; has '"listener":"mcp"'

step "2. the agent's limit is its database login: two read-only views, and a login that can only add a reminder"
for u in iron_agent_read iron_agent_act; do
  P=$(secret ${u}_password)
  if [ -z "$(sql_value "SELECT 1 FROM pg_roles WHERE rolname = '$u'")" ]; then sqli postgres postgres "CREATE ROLE $u LOGIN PASSWORD '$P';"; else sqli postgres postgres "ALTER ROLE $u PASSWORD '$P';"; fi
done
sqlf "$DB" iron_owner db/agent.sql
psql_try iron_agent_read "$DB" "SELECT id FROM agent_overdue_orders ORDER BY id LIMIT 1"; BODY=$OUT; has "(1 row)"
psql_try iron_agent_read "$DB" "SELECT * FROM customers";                                 BODY=$OUT; has "permission denied for table customers"
psql_try iron_agent_read "$DB" "INSERT INTO agent_reminders (order_id, recorded_by) VALUES (4, 'x')"; BODY=$OUT; has "permission denied for view agent_reminders"
psql_try iron_agent_act "$DB" "INSERT INTO reminders (order_id, recorded_by) VALUES ($ONTIME, 'x')"; BODY=$OUT; has "a reminder is only for an overdue, undelivered order"
psql_try iron_agent_act "$DB" "UPDATE orders SET status = 'completed' WHERE id = 4";      BODY=$OUT; has "permission denied for table orders"
psql_try iron_agent_act "$DB" "SELECT address FROM orders WHERE id = 4";                  BODY=$OUT; has "permission denied for table orders"
echo "   row security: order 6 is not overdue, so the action login does not see it"
psql_try iron_agent_act "$DB" "SELECT 'beyond=' || count(*) FROM orders WHERE id = 6"; BODY=$OUT; has "beyond=0"
psql_try iron_agent_act "$DB" "DELETE FROM reminders";                                    BODY=$OUT; has "permission denied for table reminders"
echo "   a temporary table named orders does not stand in for the real one inside the trigger:"
psql_try iron_agent_act "$DB" "CREATE TEMP TABLE orders (id int, status text, due_at timestamptz); INSERT INTO orders VALUES ($ONTIME, 'accepted', now() - interval '99 days'); INSERT INTO reminders (order_id, recorded_by) VALUES ($ONTIME, 'x')"
BODY=$OUT; has "a reminder is only for an overdue, undelivered order"

step "3. a project of its own, registered with the narrow login (the agent's role joins the read list only: enough for its calls to be recorded, not enough to add definitions or templates)"
if [ -n "$(state_get agent_bootstrap_done)" ]; then
  echo "  ok   the reminders project exists (re-run); kept"
else
  req POST "$SYS/project" "${SUP[@]}" -d "{
    \"org_id\": \"$ORG\", \"project_id\": \"$RMD\", \"name\": \"Reminders\", \"abbreviation\": \"rmd\",
    \"description\": \"The AI reminder agent's project\",
    \"database\": [{\"host_details\": [{\"host\": \"postgres\", \"port\": \"5432\"}], \"username\": \"iron_agent_read\", \"password\": \"$(state_get iron_agent_read_password)\",
                   \"db_name\": \"$DB\", \"db_type\": \"postgres\", \"ssl_mode\": \"disable\"}],
    \"project_read_roles\": \"admin,builder,reminder-agent\", \"project_write_roles\": \"admin,builder\", \"project_delete_roles\": \"admin\"}"
  expect "POST /minimal/system/api/v1/project (reminders)" 201
  coverage "create the agent's project" "REST (bootstrap)" "POST /system/api/v1/project" "no reminders-project token yet"
  req POST "$SYS/space" "${SUP[@]}" -d '[{"space_id": "dev", "org_id": "ironing", "project_id": "reminders", "name": "Dev", "description": "The agent space", "email": "ops@example.test"}]'
  expect "POST /minimal/system/api/v1/space (reminders)" 201
  req PATCH "$SYS/space/mcp" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:ironing-admin" -H "X-User-Roles: admin" -H "X-Org-Id: $ORG" -H "X-Project-Id: $RMD" -H "X-Space-Id: $SPACE" -H "Content-Type: application/json" -d '{"space_id": "dev", "org_id": "ironing", "project_id": "reminders", "enabled": true}'
  expect "PATCH /minimal/system/api/v1/space/mcp (reminders)" 200
fi
echo "   creating the project catalogues the database; wait until every table is known, the login sees almost none of them"
for _ in $(seq 1 45); do
  req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${SUP[@]}"
  N=$(printf '%s' "$BODY" | python3 -c '
import json, sys
rows = json.load(sys.stdin)
names = {r["table_name"] for r in rows}
need = {"settings", "customers", "providers", "orders", "payments", "reminders"}
print(len(rows) if need <= names else 0)' 2>/dev/null || echo 0)
  [ "$N" != 0 ] && break
  sleep 2
done
[ "$N" != 0 ] && echo "  ok   the reminders project catalogues the database: $N objects, all 6 tables among them" || { echo "  FAIL the 6 tables never appeared in the reminders catalog"; FAILS=$((FAILS + 1)); }

step "4. the builder's reminders token and a session, then index the two agent views over MCP"
if [ -z "$(state_get builder_reminders_token)" ]; then
  req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $RMD" -H "X-Space-Id: $SPACE" -H "X-User-Id: iron-builder" -H "X-User-Roles: builder" -H "Content-Type: application/json" -d '{"name": "iron-builder-rmd", "description": "The chain builder, reminders project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
  expect "POST /minimal/system/api/v1/access/token (builder, reminders)" 201
  state_put builder_reminders_token "$(jget access_token)"; rm -f "$STATE/builder_reminders_token.session"
  coverage "the builder's reminders-project token" "REST (bootstrap)" "POST /system/api/v1/access/token" "a token is project-bound: one per project"
fi
state_put agent_bootstrap_done "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
OUT=$(mcp start-session "Chain builder (reminders)" "Building the reminder agent (agent step)"); BODY=$OUT
case $OUT in *session_id*) echo "  ok   start_ai_session (builder, reminders)" ;; *) echo "  FAIL start_ai_session (builder, reminders)  $(printf '%s' "$OUT" | cut -c1-200)"; FAILS=$((FAILS + 1)) ;; esac
for v in agent_overdue_orders agent_reminders; do mcp_ok "index_project_table ($v)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\"}"; has '"table_type": "VIEW"'; done

step "5. its governance: the two views are read by its role over MCP (an MCP read also needs the direct read verb open, and the template names nobody for direct); every other object is closed"
if [ -z "$(state_get agent_read_template_id)" ]; then
  mcp_ok "create_permission_template (agent-read)" create_permission_template '{"name": "agent-read", "description": "The reminder agent reads its two views.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "reminder-agent", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}'
  state_put agent_read_template_id "$(jmcp template_id)"
  mcp_ok "create_permission_template (agent-none)" create_permission_template '{"name": "agent-none", "description": "Nobody.", "auto_api_create_roles": "", "auto_api_read_roles": "", "auto_api_update_roles": "", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "", "mcp_update_roles": "", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}'
  state_put agent_none_template_id "$(jmcp template_id)"
else
  echo "  ok   agent-read and agent-none templates already exist (re-run); kept"
fi
READ_T=$(state_get agent_read_template_id)
NONE_T=$(state_get agent_none_template_id)
for v in agent_overdue_orders agent_reminders; do
  mcp_ok "assign_table_permission ($v)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"template_id\": \"$READ_T\"}"
  mcp_ok "set_table_lock_mask ($v: direct read + mcp read open)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"table_create_locked\": true, \"table_read_locked\": false, \"table_update_locked\": true, \"table_delete_locked\": true, \"mcp_create_locked\": true, \"mcp_read_locked\": false, \"mcp_update_locked\": true, \"mcp_delete_locked\": true, \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
done
# every other catalogued object in this project (the 6 tables, and the marketplace's views if
# the catalog lists them) gets the none template and a full lock - read the live catalog, assume nothing
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${SUP[@]}"
OTHERS=$(printf '%s' "$BODY" | python3 -c '
import json, sys
rows = json.load(sys.stdin)
print(" ".join(sorted(r["table_name"] for r in rows if r["table_name"] not in ("agent_overdue_orders", "agent_reminders"))))')
echo "   objects to close in the reminders project: $OTHERS"
for t in $OTHERS; do
  mcp_ok "assign_table_permission ($t: none)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$t\", \"template_id\": \"$NONE_T\"}"
  mcp_ok "set_table_lock_mask ($t: closed)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$t\", \"table_create_locked\": true, \"table_read_locked\": true, \"table_update_locked\": true, \"table_delete_locked\": true, \"mcp_create_locked\": true, \"mcp_read_locked\": true, \"mcp_update_locked\": true, \"mcp_delete_locked\": true, \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
done
coverage "the agent project's governance" "MCP" "create_permission_template, assign_table_permission, set_table_lock_mask" ""

step "6. the agent's token: the agent channel, only the role it needs - and, new on 0.69.2, key_type gates each tool's verb (reads need r, so the working key is cr--) and its user id carries no mcp: prefix"
if [ -z "$(state_get agent_token)" ]; then
  req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $RMD" -H "X-Space-Id: $SPACE" -H "X-User-Id: iron-reminder" -H "X-User-Roles: reminder-agent" -H "Content-Type: application/json" -d '{"name": "reminder-agent", "description": "Reads overdue orders and records one reminder per order", "roles": "reminder-agent", "key_type": "cr--", "token_type": "mcp", "expires_in_days": 7}'
  expect "POST /minimal/system/api/v1/access/token (reminder-agent, cr--, unprefixed user id)" 201; has '"owner_id":"iron-reminder"'
  state_put agent_token "$(jget access_token)"; rm -f "$STATE/agent_token.session"
else
  echo "  ok   agent token already minted (re-run); kept"
fi
coverage "the agent's token (cr--, unprefixed user id)" "REST (semantic)" "POST /system/api/v1/access/token" "key_type gates each tool's verb: an agent that reads and acts needs cr--"

step "7. the standing session: a tools/call with no session id works; start_ai_session still groups calls for the audit trail"
MCP_TOKEN_FILE=$STATE/agent_token; rm -f "$STATE/agent_token.session"
mcp_ok "meta_list_tables with NO X-Session-Id (standing session)" meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}"
coverage "MCP call without a session" "MCP" "tools/call (no X-Session-Id)" "a bare tools/call works: the session is standing"

step "8. take the agent's role out of the project's read list and recording stops; put it back"
req PUT "$SYS/project" "${SUP[@]}" -d '{"org_id": "ironing", "project_id": "reminders", "project_read_roles": "admin,builder", "project_write_roles": "admin,builder"}'
expect "PUT /minimal/system/api/v1/project (reminder-agent out of the lists)" 200
rm -f "$STATE/agent_token.session"
OUT=$(mcp start-session "Reminder agent" "without its role in the lists" 2>&1 || true); BODY=$OUT
echo "  $(printf '%s' "$OUT" | mask | cut -c1-200)"; has "caller does not hold a role permitted"
OUT=$(mcp call meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}" 2>&1 || true)
echo "   a bare tools/call with the role out of the lists: $(printf '%s' "$OUT" | mask | cut -c1-160)"
req PUT "$SYS/project" "${SUP[@]}" -d '{"org_id": "ironing", "project_id": "reminders", "project_read_roles": "admin,builder,reminder-agent", "project_write_roles": "admin,builder"}'
expect "PUT /minimal/system/api/v1/project (reminder-agent back in the lists)" 200
rm -f "$STATE/agent_token.session"

step "9. a governed action: the reminder is a definition in the agent's project. Its mcp block names the agent's role, the overdue rule is in its SQL, and it runs with the iron_agent_act login"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
if [ -z "$(state_get remind_definition_id)" ]; then
  mcp_ok "create_definition (reminders/record)" create_definition "$(render reminders-record | yaml_doc)"
  has '"final_url": "iron/rmd/reminders/record"'
  REMIND_DEF=$(printf '%s' "$OUT" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["definition_id"])')
  state_put remind_definition_id "$REMIND_DEF"
  coverage "register the agent's definition" "MCP" "create_definition" ""
else
  REMIND_DEF=$(state_get remind_definition_id)
  mcp_ok "update_definition (reminders/record, re-run: re-registered as in the repo)" update_definition "$(render reminders-record | yaml_doc)"
fi

step "10. the agent starts its own session, looks around, and reads its two views"
MCP_TOKEN_FILE=$STATE/agent_token
OUT=$(mcp start-session "Reminder agent" "Reading overdue orders and recording reminders")
case $OUT in *session_id*) echo "  ok   start_ai_session (reminder-agent)" ;; *) echo "  FAIL start_ai_session (reminder-agent)"; FAILS=$((FAILS + 1)) ;; esac
mcp_ok "meta_list_tables" meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}"
mcp_ok "auto_read_rows (agent_overdue_orders)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_overdue_orders\", \"page_size\": 5, \"page_number\": 0, \"query\": {\"oy\": \"id.as\"}}"
has '"reminded": false'
mcp_ok "auto_read_rows (agent_reminders)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_reminders\", \"page_size\": 5, \"page_number\": 0}"
echo "   the tables behind them are not for it"
mcp_refused "auto_read_rows (orders, a raw table)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"orders\", \"page_size\": 3, \"page_number\": 0}"
has 'locked for read for every caller'
mcp_refused "auto_read_rows (customers)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"customers\", \"page_size\": 3, \"page_number\": 0}"
coverage "the agent reads its views" "MCP" "start_ai_session, meta_list_tables, auto_read_rows" ""

step "11. one reminder per overdue order; an order not yet due is refused; a second reminder is refused"
mcp_ok "call_api (remind order $LATE, overdue)" call_api "$(printf "$REMIND" "$LATE")"
has '"recorded_by": "iron-reminder"'
state "SELECT recorded_by FROM reminders WHERE order_id = $LATE"; same "the reminder on order $LATE" "$OUT" "iron-reminder"
mcp_refused "call_api (remind order $ONTIME, not due yet)" call_api "$(printf "$REMIND" "$ONTIME")"
has 'reminder refused'
state "SELECT count(*) FROM reminders WHERE order_id = $ONTIME"; same "reminders written for order $ONTIME" "$OUT" "0"
mcp_refused "call_api (remind order $LATE again)" call_api "$(printf "$REMIND" "$LATE")"
has 'reminder refused'
mcp_ok "call_api (remind order $LATE2, the other overdue one)" call_api "$(printf "$REMIND" "$LATE2")"
state "SELECT string_agg(order_id::text, ' ' ORDER BY order_id) FROM reminders"; same "orders with a reminder" "$OUT" "$LATE $LATE2"
coverage "the agent records reminders" "MCP" "call_api" ""

step "12. it cannot edit anything directly: update is not in its cr-- key"
mcp_refused "auto_update_rows (agent_reminders)" auto_update_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_reminders\", \"set\": \"recorded_by.x\", \"query\": {\"id\": \"eq.1\"}}"
has "key_type does not permit"
mcp_refused "auto_update_rows (orders)" auto_update_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"orders\", \"set\": \"status.completed\", \"query\": {\"id\": \"eq.4\"}}"
has "key_type does not permit"

step "13. its role is not in the write list, so it cannot add anything; its cr-- key cannot update anything, and cannot be widened"
REMINDERS_BEFORE=$(sql_value "SELECT count(*) FROM reminders" "$DB")
mcp_refused "create_access_token (a broader key than the caller's own)" create_access_token '{"name": "agent-crud", "description": "a wider key", "roles": "reminder-agent", "key_type": "crud", "token_type": "mcp", "expires_in_days": 1}'
has 'key_type may not grant a letter the presenting token lacks'
mcp_refused "create_permission_template (the agent's own)" create_permission_template '{"name": "agent-wants-more", "description": "made by the agent", "auto_api_create_roles": "", "auto_api_read_roles": "reminder-agent", "auto_api_update_roles": "reminder-agent", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "reminder-agent", "mcp_update_roles": "reminder-agent", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}'
has 'not hold a role permitted'
DOC=$(render reminders-record | sed -e 's#reminders/record#reminders/peek#' -e 's#user_id: iron-builder#user_id: iron-reminder#')
mcp_refused "create_definition (the agent registers a query of its own)" create_definition "$(printf '%s' "$DOC" | yaml_doc)"
has 'not hold a role permitted to create definitions'
mcp_refused "assign_table_permission (the agent assigns the read template to a raw table)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"reminders\", \"template_id\": \"$READ_T\"}"
has 'key_type does not permit'
mcp_refused "set_table_lock_mask (the agent opens its own update verb)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"agent_reminders\", \"table_update_locked\": false, \"mcp_update_locked\": false}"
has 'key_type does not permit'
state "SELECT count(*) FROM reminders"; same "the reminders are unchanged" "$OUT" "$REMINDERS_BEFORE"
coverage "the agent at the Minimal layer's edges" "MCP" "create_access_token (refused), create_permission_template (refused), assign_table_permission (refused), set_table_lock_mask (refused)" "a token may not mint a broader one and u-class tools are refused to a cr-- key; the database login stays the final line (steps 2 and 14)"

step "14. the definition is closed to the agent too: it cannot export it (so no database password) or rewrite it, and even a rule-free YAML cannot act outside the database's rule"
MCP_TOKEN_FILE=$STATE/agent_token
OUT=$(mcp call get_definition "{\"definition_id\": \"$REMIND_DEF\"}")
case $OUT in *"$(state_get iron_agent_act_password)"*) echo "  FAIL get_definition shows the reminder login's password"; FAILS=$((FAILS + 1)) ;; *) echo "  ok   get_definition does not show the reminder login's password" ;; esac
mcp_refused "export_definition (the one tool that returns the password)" export_definition "{\"definition_id\": \"$REMIND_DEF\"}"
has 'not hold a role permitted to export definitions'
DOC=$(render reminders-record | python3 -c 'import sys; print(sys.stdin.read().replace("AND o.due_at + make_interval(mins => s.reminder_grace_minutes) < now()", ""))' | sed -e 's#user_id: iron-builder#user_id: iron-reminder#')
mcp_refused "update_definition (the agent rewrites the overdue rule out - refused by its key now)" update_definition "$(printf '%s' "$DOC" | yaml_doc)"
has 'key_type does not permit'
echo "   even a YAML without the rule cannot act outside the database: the builder registers the rule-free variant, and the trigger still refuses"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
DOC=$(render reminders-record | python3 -c 'import sys; print(sys.stdin.read().replace("AND o.due_at + make_interval(mins => s.reminder_grace_minutes) < now()", ""))')
mcp_ok "update_definition (the rule-free variant, by the builder, as a what-if)" update_definition "$(printf '%s' "$DOC" | yaml_doc)"
MCP_TOKEN_FILE=$STATE/agent_token
mcp_refused "call_api (remind order $ONTIME, not due - row security holds whatever the YAML says)" call_api "$(printf "$REMIND" "$ONTIME")"
has 'reminder refused'            # row security hides an order that is not overdue, so the insert finds nothing
state "SELECT count(*) FROM reminders WHERE order_id = $ONTIME"; same "reminders written for order $ONTIME" "$OUT" "0"
echo "   the builder puts the definition back"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
mcp_ok "update_definition (reminders/record, as registered)" update_definition "$(render reminders-record | yaml_doc)"
coverage "the YAML is not the bound" "MCP" "export_definition, update_definition, call_api" "with the role in the read list only, export_definition is refused; a rule-free YAML registered as a what-if is still held by row security"

step "15. the reminder is claimed first, so two reminders for one order at the same instant cannot both go through (scripts/race.py remind)"
RACE=$(python3 "$ROOT/scripts/race.py" remind 2>&1) || true
printf '%s\n' "$RACE" > "$ROOT/docs/race-remind.out.txt"
printf '%s\n' "$RACE" | head -4; echo "   ..."; printf '%s\n' "$RACE" | tail -1
trace_cmd "python3 scripts/race.py remind"; trace_answer "$(printf '%s\n' "$RACE" | head -4)
...
$(printf '%s\n' "$RACE" | tail -1)"
case $RACE in *"remind: 10 of 10 rounds had exactly one winner"*) echo "  ok   10 of 10 rounds had exactly one reminder" ;; *) echo "  FAIL a round did not have exactly one reminder (docs/race-remind.out.txt)"; FAILS=$((FAILS + 1)) ;; esac

finish
