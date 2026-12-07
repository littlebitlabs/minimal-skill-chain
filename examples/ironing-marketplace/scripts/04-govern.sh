#!/usr/bin/env bash
# Chain step 4 - Govern: who may do what. Three gates: the role (a template), table governance (is a verb open
# at all) and the rows (one column bound to X-User-Id). Each audience gets views that carry its scope column.
. "$(dirname "$0")/lib.sh"
chapter "Chapter 4 - Govern"
AUTO="$M/minimal/api/rest/auto/v1/iron/mkt/pg/$DB"
IDS="?ps=50&pg=0&oy=id.as&fc=id"
ids() { printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))'; }
VIEWS="providers_near_me open_requests my_orders provider_jobs"
SERVED="settings customers providers $VIEWS"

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
lock_read_only() {
  mcp_ok "set_table_lock_mask ($1)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$1\",
    \"table_create_locked\": true, \"table_read_locked\": false, \"table_update_locked\": true, \"table_delete_locked\": true,
    \"mcp_create_locked\": true, \"mcp_read_locked\": true, \"mcp_update_locked\": true, \"mcp_delete_locked\": true,
    \"m2m_create_locked\": true, \"m2m_read_locked\": true, \"m2m_update_locked\": true, \"m2m_delete_locked\": true}"
}
rule() { mcp_ok "set_table_rls ($1 on $2)" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$1\", \"rls_column_name\": \"$2\", \"rls_header_key\": \"X-User-Id\"}"; }
# sees WHO ROLE OBJECT "expected ids"
sees() { as "$1" "$2"; req GET "$AUTO/$3$IDS" "${FIVE[@]}"; expect "GET .../$3 as $1" 200; same "$1 sees in $3" "$(ids)" "$4"; }

step "1. before any rule: a served object with no template is open to any role's direct read"
sees cody customer customers "cara carl cleo cody"

step "2. the four audience views, indexed one by one over MCP"
if [ -z "$(sql_value "SELECT 1 FROM information_schema.views WHERE table_name = 'open_requests'" "$DB")" ]; then
  sqlf "$DB" iron_owner db/views.sql
else
  echo "  ok   views already in place (re-run); kept"
fi
for v in $VIEWS; do mcp_ok "index_project_table ($v)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\"}"; done
coverage "index the audience views" "MCP" "index_project_table" ""

step "3. the role gate: one template per audience (an empty list means nobody)"
template settings-all "Everyone signed in reads the platform settings." "operator,customer,provider"; ALL_T=$TID
template customer-doors "A customer's own profile, neighbourhood and orders." customer;              CUST_T=$TID
template provider-doors "A provider's own profile, open requests and jobs." provider;                PROV_T=$TID
template none "Nobody." "";                                                                          NONE_T=$TID
assign "$ALL_T" settings
assign "$CUST_T" customers providers_near_me my_orders
assign "$PROV_T" providers open_requests provider_jobs
assign "$NONE_T" orders payments reminders
coverage "permission templates and assignments" "MCP" "create_permission_template, assign_table_permission" ""

step "4. table governance: only the direct read is open on every served object"
for t in $SERVED; do lock_read_only "$t"; done
coverage "table governance (locks)" "MCP" "set_table_lock_mask" ""

step "5. the rows gate, refusals first: a rule cannot follow a relation, and X-Org-Id cannot carry a scope"
mcp_refused "set_table_rls with the column orders.customer_id" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_orders\", \"rls_column_name\": \"orders.customer_id\", \"rls_header_key\": \"X-User-Id\"}"
has 'cannot be used as a scope column'
mcp_refused "set_table_rls keyed on X-Org-Id" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_orders\", \"rls_column_name\": \"customer_id\", \"rls_header_key\": \"X-Org-Id\"}"
has 'already has a meaning on every request'
coverage "row-rule refusals (relation, X-Org-Id)" "MCP" "set_table_rls (isError)" ""

step "6. the six rules: one column of one object, bound to X-User-Id"
rule customers id
rule providers id
rule providers_near_me customer_id
rule my_orders customer_id
rule open_requests provider_id
rule provider_jobs provider_id
coverage "row rules" "MCP" "set_table_rls" ""

step "7. the same request, different rows: every audience's ids, exactly"
sees cara customer customers "cara"
sees cara customer my_orders "1 5"
sees carl customer my_orders "4 6"
sees cleo customer my_orders "2"
sees cody customer my_orders "3 7"
sees cara customer providers_near_me "paul pia"
sees cleo customer providers_near_me "priya"
sees cody customer providers_near_me "paul"
sees pia provider providers "pia"
sees pia provider open_requests "1"
sees paul provider open_requests "1 3"
sees priya provider open_requests "2"
sees pia provider provider_jobs "5 6"
sees paul provider provider_jobs "4 7"
sees priya provider provider_jobs ""

step "8. the broadcast gives nothing away: distance, pieces and price, no name, phone or address"
as paul provider; req GET "$AUTO/open_requests?ps=5&pg=0&oy=id.as" "${FIVE[@]}"; expect "paul's open requests" 200
same "the columns a provider gets before winning" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(sorted(json.load(sys.stdin)[0])))')" \
  "distance_km estimate id pickup_fee piece_count price_per_piece provider_id requested_at"

step "9. every door checks the role first; raw tables are closed to all"
as cara customer; req GET "$AUTO/open_requests$IDS" "${FIVE[@]}"; expect "a customer reading open_requests" 403; has 'got [customer]'
as pia provider;  req GET "$AUTO/my_orders$IDS" "${FIVE[@]}";     expect "a provider reading my_orders" 403;     has 'got [provider]'
as omar operator; req GET "$AUTO/customers$IDS" "${FIVE[@]}";     expect "the operator reading customers" 403;   has 'got [operator]'
as omar operator; req GET "$AUTO/settings?ps=1&pg=0" "${FIVE[@]}"; expect "the operator reading settings" 200
req GET "$AUTO/orders?ps=1&pg=0" "${ADMIN[@]}"; expect "GET .../orders (raw table)" 403; has 'locked for read for every caller'

step "10. a raw header is whatever the caller says; a token decides"
sees carl customer my_orders "4 6"
req GET "$AUTO/my_orders$IDS" -H "LB-Access-Token: $(state_get cara_token)" -H "X-User-Id: carl"
expect "cara's token with a spoofed X-User-Id: carl" 200; same "cara's token still sees her own" "$(ids)" "1 5"

step "11. a verb open with no role listed is still refused"
mcp_ok "set_table_lock_mask (settings: update open for the check)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"settings\", \"table_update_locked\": false}"
as cara customer
req PUT "$AUTO/settings?set=pickup_fee.0&id=eq.1" "${FIVE[@]}"
expect "PUT .../settings as cara, verb open, no role listed" 403; has 'got [customer]'
mcp_ok "set_table_lock_mask (settings: closed again)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"settings\", \"table_update_locked\": true}"

finish
