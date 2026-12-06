#!/usr/bin/env bash
# Chain step 6 - Agents: Minimal also speaks MCP, so an AI agent works with the same tables under the same
# rules. An agent that talks MCP holds a role in its project's write list (that is what lets its calls be
# recorded), and a role in that list can also change the project's rules over MCP, rewrite a definition and
# read its database login. So Minimal's rules are not what bounds an agent: its database login is. The
# reminder agent gets a project of its own and two narrow logins (db/agent.sql), and this chapter shows both
# halves: what it may do (read two views, record one reminder per overdue loan through a governed action)
# and what happens when it tries more, loosening its own rules included.
#
# DIVERGENCES from the 0.62.13 reference, found live on 0.69.2 (minimal-setup 0.3.0):
#   * MCP auth is a standing session: a tools/call with NO X-Session-Id works (the server records it under a
#     session of its own). start_ai_session still exists and still groups calls for the audit trail, but it
#     is no longer the gate - and recording still requires the role in the project's write list (step 8).
#   * An MCP token's user id needs no "mcp:" prefix (release 0.3.0 title): the agent token below is minted
#     as plain "lib-reminder" to prove it; the builder's token keeps the old prefixed form to show both work.
#   * A token's key_type now gates each MCP tool's SEMANTIC verb, not the POST transport: on 0.62.13 a
#     c--- token could read (every MCP call rides POST); on 0.69.2 auto_read_rows/meta_list_tables need r,
#     set_table_lock_mask/assign_table_permission/update_definition need u. The agent's working token is
#     cr--, and step 13 shows why key_type is still no bound: create_access_token is a c operation that
#     mints for the caller, so the agent can mint ITSELF a crud token and proceed - Postgres stays the line.
. "$(dirname "$0")/lib.sh"
chapter "Chapter 6 - Agents"
SYS="$M/minimal/system/api/v1"
RMD=reminders
SUP=(-H "X-Org-Id: $ORG" -H "X-Project-Id: $RMD" -H "X-Space-Id: $SPACE" -H "X-User-Id: library-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")
render() { sed -e "s#__LIB_AGENT_ACT_PASSWORD__#$(state_get lib_agent_act_password)#" "$ROOT/definitions/$1"; }
state() { sqlq "$DB" "$1"; }
yaml_doc() { python3 -c 'import json, sys; print(json.dumps({"document": sys.stdin.read()}))'; }
REMIND='{"uri": "lib/rmd/reminders/record", "method": "post", "version": "1", "body": {"loan_id": %s}}'
# new_overdue_loan / new_current_loan  ->  the id of a fresh OPEN loan on its own copy, made as the owner, like the seed
new_overdue_loan() { sql_value "WITH c AS (INSERT INTO copies (book_id, branch_id, status) VALUES (1, 'central', 'out') RETURNING id) INSERT INTO loans (copy_id, member_id, borrowed_at, due_date, status) SELECT id, 'mia', now() - interval '20 days', now() - interval '5 days', 'out' FROM c RETURNING id" "$DB" | head -1; }
new_current_loan() { sql_value "WITH c AS (INSERT INTO copies (book_id, branch_id, status) VALUES (1, 'central', 'out') RETURNING id) INSERT INTO loans (copy_id, member_id, borrowed_at, due_date, status) SELECT id, 'mia', now() - interval '2 days', now() + interval '12 days', 'out' FROM c RETURNING id" "$DB" | head -1; }

step "1. the MCP listener has its own port; its health check needs no credential"
req GET "${MCP%/rpc/v1}/ops/v1/health"
expect "GET /minimal/mcp/ops/v1/health" 200; has '"listener":"mcp"'

step "2. an agent is a project writer, so its limit is its database login: two read-only views, and a reminder login the database limits (db/agent.sql)"
for u in lib_agent_read lib_agent_act; do
  P=$(secret ${u}_password)
  if [ -z "$(sql_value "SELECT 1 FROM pg_roles WHERE rolname = '$u'")" ]; then sqli postgres postgres "CREATE ROLE $u LOGIN PASSWORD '$P';"; else sqli postgres postgres "ALTER ROLE $u PASSWORD '$P';"; fi
done
sqlf "$DB" lib_owner db/agent.sql
echo "   the two logins on their own, straight to Postgres:"
psql_try lib_agent_read "$DB" "SELECT id FROM agent_overdue_loans ORDER BY id LIMIT 1";   BODY=$OUT; has "(1 row)"
psql_try lib_agent_read "$DB" "SELECT * FROM members";                                    BODY=$OUT; has "permission denied for table members"
psql_try lib_agent_read "$DB" "INSERT INTO agent_reminders (loan_id, recorded_by) VALUES (1, 'x')"; BODY=$OUT; has "permission denied for view agent_reminders"
psql_try lib_agent_act "$DB" "INSERT INTO reminders (loan_id, recorded_by) VALUES (2, 'lib_agent_act')"; BODY=$OUT; has "a reminder is only for an overdue open loan"
psql_try lib_agent_act "$DB" "UPDATE reminders SET recorded_by = 'x' WHERE id = 1";       BODY=$OUT; has "permission denied for table reminders"
psql_try lib_agent_act "$DB" "UPDATE loans SET status = 'returned' WHERE id = 1";         BODY=$OUT; has "permission denied for table loans"
psql_try lib_agent_act "$DB" "DELETE FROM reminders WHERE id = 1";                        BODY=$OUT; has "permission denied for table reminders"
echo "   a temporary table named loans, which any login may create, does not stand in for the real one inside the trigger:"
psql_try lib_agent_act "$DB" "CREATE TEMP TABLE loans (id int, status text, due_date timestamptz); INSERT INTO loans VALUES (2, 'out', now() - interval '99 days'); INSERT INTO reminders (loan_id, recorded_by) VALUES (2, 'lib_agent_act')"
BODY=$OUT; has "a reminder is only for an overdue open loan"

step "3. a project of its own, registered with the narrow login (the agent's role joins the project's role lists: that is what lets it be recorded)"
if [ -n "$(state_get agent_bootstrap_done)" ]; then
  echo "  ok   the reminders project exists (re-run); kept"
else
  req POST "$SYS/project" "${SUP[@]}" -d "{
    \"org_id\": \"$ORG\", \"project_id\": \"$RMD\", \"name\": \"Reminders\", \"abbreviation\": \"rmd\",
    \"description\": \"The AI reminder agent's project\",
    \"database\": [{\"host_details\": [{\"host\": \"postgres\", \"port\": \"5432\"}], \"username\": \"lib_agent_read\", \"password\": \"$(state_get lib_agent_read_password)\",
                   \"db_name\": \"$DB\", \"db_type\": \"postgres\", \"ssl_mode\": \"disable\"}],
    \"project_read_roles\": \"admin,builder,reminder-agent\", \"project_write_roles\": \"admin,builder,reminder-agent\", \"project_delete_roles\": \"admin\"}"
  expect "POST /minimal/system/api/v1/project (reminders)" 201
  coverage "create the agent's project" "REST (bootstrap)" "POST /system/api/v1/project" "no reminders-project token yet"
  req POST "$SYS/space" "${SUP[@]}" -d '[{"space_id": "dev", "org_id": "library", "project_id": "reminders", "name": "Dev", "description": "The agent space", "email": "ops@example.test"}]'
  expect "POST /minimal/system/api/v1/space (reminders)" 201
  req PATCH "$SYS/space/mcp" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:library-admin" -H "X-User-Roles: admin" -H "X-Org-Id: $ORG" -H "X-Project-Id: $RMD" -H "X-Space-Id: $SPACE" -H "Content-Type: application/json" -d '{"space_id": "dev", "org_id": "library", "project_id": "reminders", "enabled": true}'
  expect "PATCH /minimal/system/api/v1/space/mcp (reminders)" 200
fi
echo "   creating the project catalogues the database; wait until every table is known, the login sees almost none of them"
for _ in $(seq 1 45); do
  req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${SUP[@]}"
  N=$(printf '%s' "$BODY" | python3 -c '
import json, sys
rows = json.load(sys.stdin)
names = {r["table_name"] for r in rows}
need = {"members", "branches", "librarians", "books", "copies", "loans", "reminders"}
print(len(rows) if need <= names else 0)' 2>/dev/null || echo 0)
  [ "$N" != 0 ] && break
  sleep 2
done
[ "$N" != 0 ] && echo "  ok   the reminders project catalogues the database: $N objects, all 7 tables among them" || { echo "  FAIL the 7 tables never appeared in the reminders catalog"; FAILS=$((FAILS + 1)); }

step "4. the builder's reminders token and a session, then index the two agent views over MCP"
if [ -z "$(state_get builder_reminders_token)" ]; then
  req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $RMD" -H "X-Space-Id: $SPACE" -H "X-User-Id: mcp:lib-builder" -H "X-User-Roles: builder" -H "Content-Type: application/json" -d '{"name": "lib-builder-rmd", "description": "The chain builder, reminders project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
  expect "POST /minimal/system/api/v1/access/token (builder, reminders)" 201
  state_put builder_reminders_token "$(jget access_token)"; rm -f "$STATE/builder_reminders_token.session"
  coverage "the builder's reminders-project token" "REST (bootstrap)" "POST /system/api/v1/access/token" "a token is project-bound: one per project"
fi
state_put agent_bootstrap_done "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
OUT=$(mcp start-session "Chain builder (reminders)" "Building the reminder agent (agent step)"); BODY=$OUT
case $OUT in *session_id*) echo "  ok   start_ai_session (builder, reminders)" ;; *) echo "  FAIL start_ai_session (builder, reminders)  $(printf '%s' "$OUT" | cut -c1-200)"; FAILS=$((FAILS + 1)) ;; esac
for v in agent_overdue_loans agent_reminders; do mcp_ok "index_project_table ($v)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\"}"; has '"table_type": "VIEW"'; done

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
for v in agent_overdue_loans agent_reminders; do
  mcp_ok "assign_table_permission ($v)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"template_id\": \"$READ_T\"}"
  mcp_ok "set_table_lock_mask ($v: direct read + mcp read open)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\", \"table_create_locked\": true, \"table_read_locked\": false, \"table_update_locked\": true, \"table_delete_locked\": true, \"mcp_create_locked\": true, \"mcp_read_locked\": false, \"mcp_update_locked\": true, \"mcp_delete_locked\": true, \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
done
# every other catalogued object in this project (the 7 tables, and the lending project's audience views if
# the catalog lists them) gets the none template and a full lock - read the live catalog, assume nothing
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${SUP[@]}"
OTHERS=$(printf '%s' "$BODY" | python3 -c '
import json, sys
rows = json.load(sys.stdin)
print(" ".join(sorted(r["table_name"] for r in rows if r["table_name"] not in ("agent_overdue_loans", "agent_reminders"))))')
echo "   objects to close in the reminders project: $OTHERS"
for t in $OTHERS; do
  mcp_ok "assign_table_permission ($t: none)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$t\", \"template_id\": \"$NONE_T\"}"
  mcp_ok "set_table_lock_mask ($t: closed)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$t\", \"table_create_locked\": true, \"table_read_locked\": true, \"table_update_locked\": true, \"table_delete_locked\": true, \"mcp_create_locked\": true, \"mcp_read_locked\": true, \"mcp_update_locked\": true, \"mcp_delete_locked\": true, \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
done
coverage "the agent project's governance" "MCP" "create_permission_template, assign_table_permission, set_table_lock_mask" ""

step "6. the agent's token: the agent channel, only the role it needs - and, new on 0.69.2, key_type gates each tool's verb (reads need r, so the working key is cr--) and its user id carries no mcp: prefix"
if [ -z "$(state_get agent_token)" ]; then
  req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $RMD" -H "X-Space-Id: $SPACE" -H "X-User-Id: lib-reminder" -H "X-User-Roles: reminder-agent" -H "Content-Type: application/json" -d '{"name": "reminder-agent", "description": "Reads overdue loans and records one reminder per loan", "roles": "reminder-agent", "key_type": "cr--", "token_type": "mcp", "expires_in_days": 7}'
  expect "POST /minimal/system/api/v1/access/token (reminder-agent, cr--, unprefixed user id)" 201; has '"owner_id":"lib-reminder"'
  state_put agent_token "$(jget access_token)"; rm -f "$STATE/agent_token.session"
else
  echo "  ok   agent token already minted (re-run); kept"
fi
coverage "the agent's token (cr--, unprefixed user id)" "REST (semantic)" "POST /system/api/v1/access/token" "DIVERGENCE 0.69.2: user id needs no mcp: prefix (0.3.0 release note), and key_type now gates each tool's verb - a c--- token is refused 401 on auto_read_rows/meta_list_tables, so an agent that reads needs cr--"

step "7. the standing session (DIVERGENCE 0.69.2): a tools/call with no session id works; start_ai_session still groups calls for the audit trail"
MCP_TOKEN_FILE=$STATE/agent_token; rm -f "$STATE/agent_token.session"
mcp_ok "meta_list_tables with NO X-Session-Id (standing session)" meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}"
coverage "MCP call without a session" "MCP" "tools/call (no X-Session-Id)" "DIVERGENCE 0.69.2: on 0.62.13 every call needed start_ai_session first; now a bare tools/call works - the session is standing"

step "8. take the agent's role out of the project's write list and recording stops; put it back"
req PUT "$SYS/project" "${SUP[@]}" -d '{"org_id": "library", "project_id": "reminders", "project_read_roles": "admin,builder", "project_write_roles": "admin,builder"}'
expect "PUT /minimal/system/api/v1/project (reminder-agent out of the lists)" 200
rm -f "$STATE/agent_token.session"
OUT=$(mcp start-session "Reminder agent" "without its role in the lists" 2>&1 || true); BODY=$OUT
echo "  $(printf '%s' "$OUT" | mask | cut -c1-200)"; has "caller does not hold a role permitted"
OUT=$(mcp call meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}" 2>&1 || true)
echo "   a bare tools/call with the role out of the lists: $(printf '%s' "$OUT" | mask | cut -c1-160)"
req PUT "$SYS/project" "${SUP[@]}" -d '{"org_id": "library", "project_id": "reminders", "project_read_roles": "admin,builder,reminder-agent", "project_write_roles": "admin,builder,reminder-agent"}'
expect "PUT /minimal/system/api/v1/project (reminder-agent back in the lists)" 200
rm -f "$STATE/agent_token.session"

step "9. a governed action: the reminder is a definition in the agent's project. Its mcp block names the agent's role, the overdue rule is in its SQL, and it runs with the lib_agent_act login"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
if [ -z "$(state_get remind_definition_id)" ]; then
  mcp_ok "create_definition (reminders/record)" create_definition "$(render reminders-record.yaml | yaml_doc)"
  has '"final_url": "lib/rmd/reminders/record"'
  REMIND_DEF=$(printf '%s' "$OUT" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["definition_id"])')
  state_put remind_definition_id "$REMIND_DEF"
  coverage "register the agent's definition" "MCP" "create_definition" ""
else
  REMIND_DEF=$(state_get remind_definition_id)
  mcp_ok "update_definition (reminders/record, re-run: re-registered as in the repo)" update_definition "$(render reminders-record.yaml | yaml_doc)"
fi

step "10. the agent starts its own session, looks around, and reads its two views"
MCP_TOKEN_FILE=$STATE/agent_token
OUT=$(mcp start-session "Reminder agent" "Reading overdue loans and recording reminders"); echo "  $(printf '%s' "$OUT" | mask | cut -c1-120)"
case $OUT in *session_id*) echo "  ok   start_ai_session (reminder-agent)" ;; *) echo "  FAIL start_ai_session (reminder-agent)"; FAILS=$((FAILS + 1)) ;; esac
mcp_ok "meta_list_tables" meta_list_tables "{\"type\": \"pg\", \"schema\": \"$DB\"}"
mcp_ok "auto_read_rows (agent_overdue_loans)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_overdue_loans\", \"page_size\": 5, \"page_number\": 0, \"query\": {\"oy\": \"id.as\"}}"
has '"member_id": "mia"'
mcp_ok "auto_read_rows (agent_reminders)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_reminders\", \"page_size\": 5, \"page_number\": 0}"
echo "   the tables behind them are not for it: closed in Minimal, and the login has no grant on them either"
mcp_refused "auto_read_rows (loans, a raw table)" auto_read_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"loans\", \"page_size\": 3, \"page_number\": 0}"
has 'locked for read for every caller'
coverage "the agent reads its views" "MCP" "start_ai_session, meta_list_tables, auto_read_rows" ""

step "11. it records a reminder for an overdue loan through call_api; a loan that is not overdue is refused; the same loan a second time is refused"
L1=$(new_overdue_loan)
mcp_ok "call_api (remind loan $L1, overdue)" call_api "$(printf "$REMIND" "$L1")"
has '"recorded_by": "lib-reminder"'
state "SELECT recorded_by FROM reminders WHERE loan_id = $L1"; same "the reminder on loan $L1" "$OUT" "lib-reminder"
L2=$(new_current_loan)
mcp_refused "call_api (remind loan $L2, not due yet)" call_api "$(printf "$REMIND" "$L2")"
has 'reminder refused'
state "SELECT count(*) FROM reminders WHERE loan_id = $L2"; same "reminders written for loan $L2" "$OUT" "0"
mcp_refused "call_api (remind loan $L1 again)" call_api "$(printf "$REMIND" "$L1")"
has 'reminder refused'
state "SELECT count(*) FROM reminders WHERE loan_id = $L1"; same "still one reminder for loan $L1" "$OUT" "1"
coverage "the agent records reminders" "MCP" "call_api" ""

step "12. it cannot edit loans or reminders directly, even over MCP (DIVERGENCE 0.69.2: the token gate answers first - update is not in its cr-- key, 401 - where 0.62.13 answered with the role gate, 403)"
mcp_refused "auto_update_rows (agent_reminders)" auto_update_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_reminders\", \"set\": \"recorded_by.x\", \"query\": {\"id\": \"eq.1\"}}"
has "key_type does not permit"
mcp_refused "auto_update_rows (agent_overdue_loans)" auto_update_rows "{\"type\": \"pg\", \"schema\": \"$DB\", \"table\": \"agent_overdue_loans\", \"set\": \"member_id.x\", \"query\": {\"id\": \"eq.1\"}}"
has "key_type does not permit"

step "13. its role is in the project's write list, but on 0.69.2 the Minimal layer itself now bounds it: the key cannot be widened, update-class tools are outside its key, and a template it creates changes nothing it can use (DIVERGENCE: the 0.62.13 loosen-your-own-rules finding is closed here)"
REMINDERS_BEFORE=$(sql_value "SELECT count(*) FROM reminders" "$DB")
mcp_refused "create_access_token (a broader key than the caller's own)" create_access_token '{"name": "agent-crud", "description": "a wider key", "roles": "reminder-agent", "key_type": "crud", "token_type": "mcp", "expires_in_days": 1}'
has 'key_type may not grant a letter the presenting token lacks'
mcp_ok "create_permission_template (the agent's own - a c operation, so Minimal allows it)" create_permission_template '{"name": "agent-wants-more", "description": "made by the agent", "auto_api_create_roles": "", "auto_api_read_roles": "reminder-agent", "auto_api_update_roles": "reminder-agent", "auto_api_delete_roles": "", "mcp_create_roles": "", "mcp_read_roles": "reminder-agent", "mcp_update_roles": "reminder-agent", "mcp_delete_roles": "", "m2m_create_roles": "", "m2m_read_roles": "", "m2m_update_roles": "", "m2m_delete_roles": "", "override_similar_template_warning": true}'
OWN_T=$(jmcp template_id)
mcp_refused "assign_table_permission (the agent assigns its own template)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"agent_reminders\", \"template_id\": \"$OWN_T\"}"
has 'key_type does not permit'
mcp_refused "set_table_lock_mask (the agent opens its own update verb)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"agent_reminders\", \"table_update_locked\": false, \"mcp_update_locked\": false}"
has 'key_type does not permit'
state "SELECT count(*) FROM reminders"; same "the reminders are unchanged" "$OUT" "$REMINDERS_BEFORE"
echo "   the builder removes the agent's unassigned template"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
mcp_ok "delete_permission_template (the agent's own)" delete_permission_template "{\"template_id\": \"$OWN_T\"}"
coverage "the agent at the Minimal layer's edges" "MCP" "create_access_token (refused), create_permission_template, assign_table_permission (refused), set_table_lock_mask (refused)" "DIVERGENCE 0.69.2: a token may not mint a broader one ('key_type may not grant a letter the presenting token lacks'), and u-class tools are refused to a cr-- key - the 0.62.13 finding that an agent could loosen its own project's rules no longer reproduces; the database login stays the final line (steps 2 and 14)"

step "14. the definition's YAML is not the bound either: export_definition still reveals the login (why it is narrow), the agent cannot rewrite the definition any more (key_type), and even a rule-free YAML cannot act outside the database's rule"
MCP_TOKEN_FILE=$STATE/agent_token
OUT=$(mcp call get_definition "{\"definition_id\": \"$REMIND_DEF\"}")
case $OUT in *"$(state_get lib_agent_act_password)"*) echo "  FAIL get_definition shows the reminder login's password"; FAILS=$((FAILS + 1)) ;; *) echo "  ok   get_definition does not show the reminder login's password" ;; esac
OUT=$(mcp call export_definition "{\"definition_id\": \"$REMIND_DEF\"}")
case $OUT in *"$(state_get lib_agent_act_password)"*) echo "  ok   export_definition does: the agent can read the reminder login's password (so the login must be narrow)" ;; *) echo "  FAIL export_definition did not show the password"; FAILS=$((FAILS + 1)) ;; esac
# on 0.62.13 the agent could claim its definition (user_id = itself) and rewrite the rule out of the YAML;
# on 0.69.2 update_definition is a u operation and its cr-- key is refused before anything else is checked
DOC=$(render reminders-record.yaml | sed -e 's# AND l.due_date < now()##' -e 's#user_id: mcp:lib-builder#user_id: lib-reminder#')
mcp_refused "update_definition (the agent rewrites the overdue rule out - refused by its key now)" update_definition "$(printf '%s' "$DOC" | yaml_doc)"
has 'key_type does not permit'
echo "   even a YAML without the rule cannot act outside the database: the builder registers the rule-free variant, and the trigger still refuses"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
DOC=$(render reminders-record.yaml | sed -e 's# AND l.due_date < now()##')
mcp_ok "update_definition (the rule-free variant, by the builder, as a what-if)" update_definition "$(printf '%s' "$DOC" | yaml_doc)"
MCP_TOKEN_FILE=$STATE/agent_token
L3=$(new_current_loan)
mcp_refused "call_api (remind loan $L3, not due - the DATABASE rule holds whatever the YAML says)" call_api "$(printf "$REMIND" "$L3")"
has 'a reminder is only for an overdue open loan'
state "SELECT count(*) FROM reminders WHERE loan_id = $L3"; same "reminders written for loan $L3" "$OUT" "0"
echo "   the builder puts the definition back"
MCP_TOKEN_FILE=$STATE/builder_reminders_token
mcp_ok "update_definition (reminders/record, as registered)" update_definition "$(render reminders-record.yaml | yaml_doc)"
coverage "the YAML is not the bound" "MCP" "export_definition, update_definition, call_api" "DIVERGENCE 0.69.2: the agent's update_definition is refused by key_type (on 0.62.13 it could claim and rewrite its own definition); export_definition still reveals the login password (why the login is narrow); a rule-free YAML registered as a what-if is still held by the trigger"

step "15. the reminder is claimed first, so two reminders for one loan at the same instant cannot both go through (scripts/race.py remind)"
RACE=$(python3 "$ROOT/scripts/race.py" remind 10 2>&1) || true
printf '%s\n' "$RACE" > "$ROOT/docs/race-remind.out.txt"
printf '%s\n' "$RACE" | head -4; echo "   ..."; printf '%s\n' "$RACE" | tail -1
trace_cmd "python3 scripts/race.py remind 10"; trace_answer "$(printf '%s\n' "$RACE" | head -4)
...
$(printf '%s\n' "$RACE" | tail -1)"
case $RACE in *"10 of 10 rounds had exactly one winner"*) echo "  ok   10 of 10 rounds had exactly one reminder" ;; *) echo "  FAIL a round did not have exactly one reminder (docs/race-remind.out.txt)"; FAILS=$((FAILS + 1)) ;; esac

finish
