#!/usr/bin/env bash
# Chain step 5 - Logic: borrowing a copy is more than a row. One definition (a YAML document): the call, who
# may make it, and ordered steps in SQL and Lua that succeed or fail together - claim the copy only if it is
# still available, write the loan with a computed due date. Then: the caller cannot override who they are or
# when the loan is due, a refused call writes nothing, a failing later step undoes the claim, two members at
# the same instant give exactly one winner, and the login the definitions run with can touch only what they
# need. Definitions are registered over MCP (the builder's session).
. "$(dirname "$0")/lib.sh"
chapter "Chapter 5 - Logic"
R="$M/minimal/api/rest/v1/lib/lend"
render() { sed -e "s#__LIB_APP_PASSWORD__#$(state_get lib_app_password)#" "$ROOT/definitions/$1"; }
state() { sqlq "$DB" "$1"; }
yaml_doc() { python3 -c 'import json, sys; print(json.dumps({"document": sys.stdin.read()}))'; }

step "1. guards in the database: CHECK constraints beside the two unique indexes the schema already carries"
if [ -z "$(sql_value "SELECT 1 FROM pg_constraint WHERE conname = 'loans_dates_sane'" "$DB")" ]; then
  sqlf "$DB" lib_owner db/guards.sql
else
  echo "  ok   guards already in place (re-run); kept"
fi
echo "  ok   CHECK constraints on dates and the recorder; one open loan per copy, one reminder per loan (schema)"

step "2. register the definitions over MCP (the body is the YAML document itself)"
mcp_ok "create_definition (loans/borrow)" create_definition "$(render loans-borrow.yaml | yaml_doc)"
has '"final_url": "lib/lend/loans/borrow"'
mcp_ok "create_definition (loans/return)" create_definition "$(render loans-return.yaml | yaml_doc)"
has '"final_url": "lib/lend/loans/return"'
coverage "register the app's definitions" "MCP" "create_definition" ""

step "3. a member borrows a copy: the API exists now, with the rules you wrote"
as mo member
req POST "$R/loans/borrow?version=1" "${FIVE[@]}" -d '{"copy_id": 1}'
expect "POST /minimal/api/rest/v1/lib/lend/loans/borrow?version=1 as mo" 201; has '"member_id":"mo"'
state "SELECT member_id || ' ' || status FROM loans WHERE copy_id = 1"; same "the new loan (member, status)" "$OUT" "mo out"
state "SELECT status FROM copies WHERE id = 1";                         same "copy 1" "$OUT" "out"

step "4. the caller cannot override who they are or when the loan is due"
as mia member
req POST "$R/loans/borrow?version=1" "${FIVE[@]}" -d '{"copy_id": 2, "member_id": "max", "due_date": "1999-01-01"}'
expect "POST loans/borrow with extra body keys member_id: max, due_date: 1999" 201
state "SELECT member_id FROM loans WHERE copy_id = 2";                        same "the loan belongs to the caller" "$OUT" "mia"
state "SELECT (due_date > now() + interval '13 days') FROM loans WHERE copy_id = 2"; same "the due date is computed, not the body's" "$OUT" "t"

step "5. a copy already out, or a copy that does not exist: 424, and nothing is written"
BEFORE=$(sql_value "SELECT count(*) FROM loans" "$DB")
as max member
req POST "$R/loans/borrow?version=1" "${FIVE[@]}" -d '{"copy_id": 3}'
expect "POST loans/borrow for copy 3 (out in the seed)" 424; has 'copy is not available'
req POST "$R/loans/borrow?version=1" "${FIVE[@]}" -d '{"copy_id": 999}'
expect "POST loans/borrow for a copy that does not exist" 424
state "SELECT count(*) FROM loans"; same "loans in the table (the refused calls wrote nothing)" "$OUT" "$BEFORE"

step "6. the wrong role cannot call it"
as lena librarian
req POST "$R/loans/borrow?version=1" "${FIVE[@]}" -d '{"copy_id": 5}'
expect "POST loans/borrow as lena (a librarian)" 403
as mia member
req POST "$R/loans/return?version=1" "${FIVE[@]}" -d '{"loan_id": 1}'
expect "POST loans/return as mia (a member)" 403

step "7. all or nothing: the claim lands first, and a failing later check rolls it back"
as lena librarian
req POST "$R/loans/return?version=1" "${FIVE[@]}" -d '{"loan_id": 2}'
expect "POST loans/return as lena on loan 2 (east, liam's branch)" 424; has 'this loan is not in your branch'
state "SELECT status FROM loans WHERE id = 2"; same "loan 2 afterwards (the claim was rolled back)" "$OUT" "out"
state "SELECT status FROM copies WHERE id = 4"; same "copy 4 (still with the member)" "$OUT" "out"

step "8. the desk at work: a valid return lands, a second return of the same loan is refused"
as liam librarian
req POST "$R/loans/return?version=1" "${FIVE[@]}" -d '{"loan_id": 2}'
expect "POST loans/return as liam on loan 2 (his branch)" 201; has '"copy_id":4'
state "SELECT status FROM loans WHERE id = 2";  same "loan 2" "$OUT" "returned"
state "SELECT status FROM copies WHERE id = 4"; same "copy 4 back on the shelf" "$OUT" "available"
req POST "$R/loans/return?version=1" "${FIVE[@]}" -d '{"loan_id": 2}'
expect "POST loans/return on loan 2 again" 424; has 'loan is not open'

step "9. two members, one copy, the same instant: exactly one wins (scripts/race.py borrow: 10 rounds of two, then 3 of three)"
RACE=$(python3 "$ROOT/scripts/race.py" borrow 10 2>&1) || true
printf '%s\n' "$RACE" > "$ROOT/docs/race.out.txt"
printf '%s\n' "$RACE" | head -5; echo "   ..."; printf '%s\n' "$RACE" | tail -1
trace_cmd "python3 scripts/race.py borrow 10"; trace_answer "$(printf '%s\n' "$RACE" | head -5)
...
$(printf '%s\n' "$RACE" | tail -1)"
case $RACE in *"13 of 13 rounds had exactly one winner"*) echo "  ok   13 of 13 rounds had exactly one winner" ;; *) echo "  FAIL a round did not have exactly one winner (docs/race.out.txt)"; FAILS=$((FAILS + 1)) ;; esac
coverage "the race (simultaneous members)" "REST (semantic)" "POST /api/rest/v1/.../loans/borrow" "the racers are app callers on the direct channel, not the builder"

step "10. the login's limits are the database's: lib_app cannot read members, write a reminder, or delete"
psql_try lib_app "$DB" "SELECT * FROM members"
BODY=$OUT; has "permission denied for table members"
psql_try lib_app "$DB" "INSERT INTO reminders (loan_id, recorded_by) VALUES (1, 'lib_app')"
BODY=$OUT; has "permission denied for table reminders"
psql_try lib_app "$DB" "DELETE FROM loans WHERE id = 1"
BODY=$OUT; has "permission denied for table loans"
echo "   a step that touches anything else fails inside Postgres, whatever the YAML says"

finish
