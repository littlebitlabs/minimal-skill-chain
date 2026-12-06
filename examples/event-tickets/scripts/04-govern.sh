#!/usr/bin/env bash
# Chain step 4 - Govern: who may do what. Three gates: the role (a permission template), table governance
# (is a verb open at all, per channel) and the rows (one column bound to one header). A row rule binds ONE
# column of ONE object, so each audience gets its own door: a view that carries its scope column.
# Templates, assignments, locks and rules all travel over MCP here (the builder's session).
. "$(dirname "$0")/lib.sh"
chapter "Chapter 4 - Govern"
AUTO="$M/minimal/api/rest/auto/v1/tix/box/pg/$DB"
SYS="$M/minimal/system/api/v1"
IDS="?ps=10&pg=0&oy=id.as&fc=id"
ids() { printf '%s' "$BODY" | python3 -c 'import json, sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))'; }

# template NAME DESCRIPTION "direct read roles"  ->  TID (everything else empty: nobody)
template() {
  mcp_ok "create_permission_template ($1)" create_permission_template "{\"name\": \"$1\", \"description\": \"$2\",
    \"auto_api_create_roles\": \"\", \"auto_api_read_roles\": \"$3\", \"auto_api_update_roles\": \"\", \"auto_api_delete_roles\": \"\",
    \"mcp_create_roles\": \"\", \"mcp_read_roles\": \"\", \"mcp_update_roles\": \"\", \"mcp_delete_roles\": \"\",
    \"m2m_create_roles\": \"\", \"m2m_read_roles\": \"\", \"m2m_update_roles\": \"\", \"m2m_delete_roles\": \"\",
    \"override_similar_template_warning\": true}"
  TID=$(jmcp template_id)
}
assign() { local tid=$1 t; shift; for t in "$@"; do mcp_ok "assign_table_permission ($t)" assign_table_permission "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$t\", \"template_id\": \"$tid\"}"; done; }
# lock_read_only TABLE: direct read open, every other verb and channel locked
lock_read_only() {
  mcp_ok "set_table_lock_mask ($1)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$1\",
    \"table_create_locked\": true, \"table_read_locked\": false, \"table_update_locked\": true, \"table_delete_locked\": true,
    \"mcp_create_locked\": true, \"mcp_read_locked\": true, \"mcp_update_locked\": true, \"mcp_delete_locked\": true,
    \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
}

step "1. before any rule: a served object with no template is open to any role's direct read"
as ana fan
req GET "$AUTO/events$IDS" "${FIVE[@]}"
expect "GET .../events as ana (a fan), before any template" 200; same "the events ana can read, all of them" "$(ids)" "1 2 3"

step "2. each audience gets its door: the four views, indexed one by one over MCP (the project-level index catalogs tables, not views)"
sqlf "$DB" tix_owner db/views.sql
for v in open_seats my_orders gate_tickets organiser_sales; do
  mcp_ok "index_project_table ($v)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\"}"
done
coverage "index the audience views" "MCP" "index_project_table" ""

step "3. the role gate: one template per audience (an empty list means nobody), assigned over MCP"
# the box project was created while the database was empty, so only the objects indexed for serving are
# catalogued: events and the four views. The raw tables were never indexed (so never served: 412), and an
# object that is not catalogued cannot be templated (the assign returns 404). That is the point - they have
# no door at all. (Contrast the agent's care project, created after the schema, which catalogues every table
# and so must lock each one explicitly: chapter 6.)
template fan-doors "A fan reads what is on sale and their own tickets." fan;            FAN_T=$TID
template gate-doors "Gate staff read the tickets of their own event." gate;             GATE_T=$TID
template organiser-doors "An organiser reads their own sales." organiser;               ORG_T=$TID
template events-public "Everyone signed in reads the catalogue." "fan,gate,organiser";  EVENTS_T=$TID
assign "$FAN_T" open_seats my_orders
assign "$GATE_T" gate_tickets
assign "$ORG_T" organiser_sales
assign "$EVENTS_T" events
coverage "permission templates and assignments" "MCP" "create_permission_template, assign_table_permission" ""

step "4. table governance: exactly one verb open (the direct read) on every served object, on every channel else nothing"
for t in events open_seats my_orders gate_tickets organiser_sales; do lock_read_only "$t"; done
coverage "table governance (locks)" "MCP" "set_table_lock_mask" ""

step "5. the rows gate, refusals first: a rule cannot follow a relation, and X-Org-Id cannot carry a scope"
mcp_refused "set_table_rls on my_orders with the column orders.fan_id" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_orders\", \"rls_column_name\": \"orders.fan_id\", \"rls_header_key\": \"X-User-Id\"}"
has 'cannot be used as a scope column'
mcp_refused "set_table_rls on my_orders keyed on X-Org-Id" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_orders\", \"rls_column_name\": \"fan_id\", \"rls_header_key\": \"X-Org-Id\"}"
has 'already has a meaning on every request'
coverage "row-rule refusals (relation, X-Org-Id)" "MCP" "set_table_rls (isError)" ""

step "6. the real rules: one column of one object, bound to X-User-Id, over MCP"
for r in "my_orders fan_id" "gate_tickets viewer_id" "organiser_sales organiser_id"; do
  set -- $r
  mcp_ok "set_table_rls ($1 on $2)" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$1\", \"rls_column_name\": \"$2\", \"rls_header_key\": \"X-User-Id\"}"
done
coverage "row rules" "MCP" "set_table_rls" ""

step "7. the same request returns different rows for different callers: every audience's ids, exactly"
as ana fan;        req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";       expect "GET .../my_orders as ana" 200;        same "ana's tickets" "$(ids)" "1 3"
as ben fan;        req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";       expect "GET .../my_orders as ben" 200;        same "ben's tickets" "$(ids)" "2"
as cy fan;         req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";       expect "GET .../my_orders as cy" 200;         same "cy's tickets (none)" "$(ids)" ""
as gus gate;       req GET "$AUTO/gate_tickets$IDS" "${FIVE[@]}";    expect "GET .../gate_tickets as gus" 200;     same "gus's gate list (event 1)" "$(ids)" "1 2"
as gia gate;       req GET "$AUTO/gate_tickets$IDS" "${FIVE[@]}";    expect "GET .../gate_tickets as gia" 200;     same "gia's gate list (event 2)" "$(ids)" "3"
as ollie organiser; req GET "$AUTO/organiser_sales$IDS" "${FIVE[@]}"; expect "GET .../organiser_sales as ollie" 200; same "ollie's sales (events 1 and 3)" "$(ids)" "1 2"
as oren organiser;  req GET "$AUTO/organiser_sales$IDS" "${FIVE[@]}"; expect "GET .../organiser_sales as oren" 200;  same "oren's sales (event 2)" "$(ids)" "3"
as ana fan;        req GET "$AUTO/open_seats$IDS" "${FIVE[@]}";      expect "GET .../open_seats as ana" 200;       same "what is on sale (every fan)" "$(ids)" "3 4 6 7 8 9"

step "8. every door checks the role first: nobody uses another audience's door"
as ana fan;         req GET "$AUTO/gate_tickets$IDS" "${FIVE[@]}";    expect "GET .../gate_tickets as ana (a fan)" 403;        has 'got [fan]'
as gus gate;        req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";       expect "GET .../my_orders as gus (gate staff)" 403;      has 'got [gate]'
as ollie organiser; req GET "$AUTO/open_seats$IDS" "${FIVE[@]}";      expect "GET .../open_seats as ollie (an organiser)" 403; has 'got [organiser]'
req GET "$AUTO/internal_notes?ps=1&pg=0" "${ADMIN[@]}";               expect "GET .../internal_notes (still not served)" 412

step "9. a raw header is whatever the caller says; a token decides the value"
as ben fan
req GET "$AUTO/my_orders$IDS" "${FIVE[@]}"
expect "raw header X-User-Id: ben" 200; same "the tickets a raw header ben gets" "$(ids)" "2"
req GET "$AUTO/my_orders$IDS" -H "LB-Access-Token: $(state_get ana_token)" -H "X-User-Id: ben"
expect "token for ana, with a spoofed X-User-Id: ben" 200; same "the tickets ana's token gets" "$(ids)" "1 3"

step "10. a verb open with no role listed is still refused: the template names nobody for the update"
mcp_ok "set_table_lock_mask (events: direct update open for the check)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"events\", \"table_update_locked\": false}"
as ana fan
req PUT "$AUTO/events?set=venue.Yard&id=eq.3" "${FIVE[@]}"
expect "PUT .../events as ana, the verb open and no role listed for it" 403; has 'got [fan]'
mcp_ok "set_table_lock_mask (events: closed again)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"events\", \"table_update_locked\": true}"

finish
