#!/usr/bin/env bash
# Chain step 4 - Govern: who may do what. Three gates: the role (a permission template), table governance
# (is a verb open at all, per channel) and the rows (one column bound to one header). A row rule binds ONE
# column of ONE object, so each audience gets its own door: a view that carries its scope column.
# Templates, assignments, locks and rules all travel over MCP here (the builder's session).
. "$(dirname "$0")/lib.sh"
chapter "Chapter 4 - Govern"
AUTO="$M/minimal/api/rest/auto/v1/lib/lend/pg/$DB"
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
as mia member
req GET "$AUTO/books$IDS" "${FIVE[@]}"
expect "GET .../books as mia (a member), before any template" 200; same "the books mia can read, all of them" "$(ids)" "1 2 3"

step "2. each audience gets its door: the three views, indexed one by one over MCP"
if [ -z "$(sql_value "SELECT 1 FROM information_schema.views WHERE table_name = 'my_loans'" "$DB")" ]; then
  sqlf "$DB" lib_owner db/views.sql
else
  echo "  ok   views already in place (re-run); kept"
fi
for v in my_loans branch_loans available_copies; do
  mcp_ok "index_project_table ($v)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$v\"}"
done
coverage "index the audience views" "MCP" "index_project_table" ""

step "3. the role gate: one template per audience (an empty list means nobody), assigned over MCP"
# DIVERGENCE from 0.62.13: Core 0.69.2 auto-catalogues every table the DDL creates (fully locked), so the
# raw tables ARE in the catalog here and CAN be templated. On 0.62.13 they were absent ("no door at all");
# now "no object stays bare" must include them: they get the none template on top of their 4095 mask.
template member-doors "A member reads their own loans." member;                            MEMBER_T=$TID
template librarian-doors "A librarian reads the loans of their own branch." librarian;     LIB_T=$TID
template catalog-public "Everyone signed in reads the catalogue and the open shelves." "member,librarian";  CAT_T=$TID
template none "Nobody." "";                                                                NONE_T=$TID
assign "$MEMBER_T" my_loans
assign "$LIB_T" branch_loans
assign "$CAT_T" books available_copies
assign "$NONE_T" members branches copies librarians loans reminders
coverage "permission templates and assignments" "MCP" "create_permission_template, assign_table_permission" ""

step "4. table governance: exactly one verb open (the direct read) on every served object, on every channel else nothing"
for t in books my_loans branch_loans available_copies; do lock_read_only "$t"; done
coverage "table governance (locks)" "MCP" "set_table_lock_mask" ""

step "5. the rows gate, refusals first: a rule cannot follow a relation, and X-Org-Id cannot carry a scope"
mcp_refused "set_table_rls on my_loans with the column loans.member_id" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_loans\", \"rls_column_name\": \"loans.member_id\", \"rls_header_key\": \"X-User-Id\"}"
has 'cannot be used as a scope column'
mcp_refused "set_table_rls on my_loans keyed on X-Org-Id" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"my_loans\", \"rls_column_name\": \"member_id\", \"rls_header_key\": \"X-Org-Id\"}"
has 'already has a meaning on every request'
coverage "row-rule refusals (relation, X-Org-Id)" "MCP" "set_table_rls (isError)" ""

step "6. the real rules: one column of one object, bound to X-User-Id, over MCP"
for r in "my_loans member_id" "branch_loans librarian_id"; do
  set -- $r
  mcp_ok "set_table_rls ($1 on $2)" set_table_rls "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$1\", \"rls_column_name\": \"$2\", \"rls_header_key\": \"X-User-Id\"}"
done
coverage "row rules" "MCP" "set_table_rls" ""

step "7. the same request returns different rows for different callers: every audience's ids, exactly"
as mia member;      req GET "$AUTO/my_loans$IDS" "${FIVE[@]}";         expect "GET .../my_loans as mia" 200;          same "mia's loans" "$(ids)" "1 3"
as max member;      req GET "$AUTO/my_loans$IDS" "${FIVE[@]}";         expect "GET .../my_loans as max" 200;          same "max's loans" "$(ids)" "2"
as mo member;       req GET "$AUTO/my_loans$IDS" "${FIVE[@]}";         expect "GET .../my_loans as mo" 200;           same "mo's loans (none)" "$(ids)" ""
as lena librarian;  req GET "$AUTO/branch_loans$IDS" "${FIVE[@]}";     expect "GET .../branch_loans as lena" 200;     same "lena's branch (central: loans 1, 3)" "$(ids)" "1 3"
as liam librarian;  req GET "$AUTO/branch_loans$IDS" "${FIVE[@]}";     expect "GET .../branch_loans as liam" 200;     same "liam's branch (east: loan 2)" "$(ids)" "2"
as mia member;      req GET "$AUTO/available_copies$IDS" "${FIVE[@]}"; expect "GET .../available_copies as mia" 200;  same "the open shelves (every member)" "$(ids)" "1 2 5"
as lena librarian;  req GET "$AUTO/available_copies$IDS" "${FIVE[@]}"; expect "GET .../available_copies as lena" 200; same "the open shelves (every librarian)" "$(ids)" "1 2 5"

step "8. every door checks the role first: nobody uses another audience's door"
as mia member;      req GET "$AUTO/branch_loans$IDS" "${FIVE[@]}";  expect "GET .../branch_loans as mia (a member)" 403;   has 'got [member]'
as lena librarian;  req GET "$AUTO/my_loans$IDS" "${FIVE[@]}";      expect "GET .../my_loans as lena (a librarian)" 403;   has 'got [librarian]'
req GET "$AUTO/loans?ps=1&pg=0" "${ADMIN[@]}";                      expect "GET .../loans (raw table, still locked)" 403;  has 'locked for read for every caller'

step "9. a raw header is whatever the caller says; a token decides the value"
as max member
req GET "$AUTO/my_loans$IDS" "${FIVE[@]}"
expect "raw header X-User-Id: max" 200; same "the loans a raw header max gets" "$(ids)" "2"
req GET "$AUTO/my_loans$IDS" -H "LB-Access-Token: $(state_get mia_token)" -H "X-User-Id: max"
expect "token for mia, with a spoofed X-User-Id: max" 200; same "the loans mia's token gets" "$(ids)" "1 3"

step "10. a verb open with no role listed is still refused: the template names nobody for the update"
mcp_ok "set_table_lock_mask (books: direct update open for the check)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"books\", \"table_update_locked\": false}"
as mia member
req PUT "$AUTO/books?set=author.Nobody&id=eq.3" "${FIVE[@]}"
expect "PUT .../books as mia, the verb open and no role listed for it" 403; has 'got [member]'
mcp_ok "set_table_lock_mask (books: closed again)" set_table_lock_mask "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"books\", \"table_update_locked\": true}"

finish
