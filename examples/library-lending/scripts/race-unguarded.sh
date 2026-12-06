#!/usr/bin/env bash
# An experiment, not a chapter: does the race in scripts/race.py catch a call that is NOT safe?
# Part A: definitions/loans-borrow-unguarded.yaml (read the copy in one step, write in the next): two members, 10 rounds.
# Part B: definitions/reminders-record-unguarded.yaml (the reminder the same way, in the agent's project): two callers, 10 rounds.
# In BOTH parts the database's own guards are switched off for the run (part A: the open-loan unique index;
# part B: the reminder unique index and the reminder login's trigger), so the definition alone is on trial,
# and put back afterwards. With them on, even these versions cannot lend or remind twice.
# Definitions are registered over MCP (the builder) and deleted over REST (admin: deleting a definition needs
# the project's delete role, which the builder role does not hold - a coverage finding on 0.62.13, re-checked here).
. "$(dirname "$0")/lib.sh"
chapter "Experiment - the same races without the guard"
D="$M/minimal/rest/definition/v1"
SUP=(-H "X-Org-Id: $ORG" -H "X-Project-Id: reminders" -H "X-Space-Id: $SPACE" -H "X-User-Id: library-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")
render() { sed -e "s#__LIB_APP_PASSWORD__#$(state_get lib_app_password)#" -e "s#__LIB_AGENT_ACT_PASSWORD__#$(state_get lib_agent_act_password)#" "$ROOT/definitions/$1"; }
yaml_doc() { python3 -c 'import json, sys; print(json.dumps({"document": sys.stdin.read()}))'; }
count_bad() { printf '%s\n' "$1" | grep -c -- '-> not ok' || true; }

# Fail closed: this script switches real guards off, so if anything stops it early they must still come back.
# The handler deletes the experiment's rows first (a unique index cannot come back over duplicates), recreates
# both indexes, re-enables the trigger, and deletes the experiment definitions. Every piece is idempotent, so
# the normal end runs it again as a no-op.
restore_guards() {
  if [ -n "${DEF_A-}" ]; then curl -s -X DELETE "$D/$DEF_A" "${ADMIN[@]}" >/dev/null 2>&1 || true; fi
  if [ -n "${DEF_B-}" ]; then curl -s -X DELETE "$D/$DEF_B" "${SUP[@]}" >/dev/null 2>&1 || true; fi
  if [ -n "${LAST_LOAN-}" ]; then
    sqli "$DB" postgres "DELETE FROM reminders WHERE loan_id > $LAST_LOAN OR id > ${LAST_REM:-2147483647}; DELETE FROM loans WHERE id > $LAST_LOAN; DELETE FROM copies WHERE id > ${LAST_COPY:-2147483647}" >/dev/null 2>&1 || true
  fi
  sqli "$DB" postgres "CREATE UNIQUE INDEX IF NOT EXISTS uq_open_loan_per_copy ON loans (copy_id) WHERE status = 'out'; CREATE UNIQUE INDEX IF NOT EXISTS uq_reminder_per_loan ON reminders (loan_id); ALTER TABLE reminders ENABLE TRIGGER reminders_limit_agent" >/dev/null 2>&1 || true
  return 0
}
trap restore_guards EXIT

step "A1. switch the database's guard off (the open-loan unique index), then register the unguarded borrow over MCP"
MCP_TOKEN_FILE=$STATE/builder_lending_token; rm -f "$STATE/builder_lending_token.session"
mcp start-session "Chain builder" "the unguarded experiment" >/dev/null 2>&1 || true
LAST_LOAN=$(sql_value "SELECT coalesce(max(id), 0) FROM loans" "$DB")
LAST_COPY=$(sql_value "SELECT coalesce(max(id), 0) FROM copies" "$DB")
sqli "$DB" postgres "DROP INDEX uq_open_loan_per_copy"
mcp_ok "create_definition (loans/borrow-unguarded)" create_definition "$(render loans-borrow-unguarded.yaml | yaml_doc)"
DEF=$(jmcp definition_id); DEF_A=$DEF

step "A2. race two members against it, 10 rounds"
RACE=$(BORROW_URI=loans/borrow-unguarded python3 "$ROOT/scripts/race.py" borrow 10 2>&1 | sed '/round 11,/,$d') || true
printf '%s\n' "$RACE" > "$ROOT/docs/race-unguarded.out.txt"
BAD=$(count_bad "$RACE")
printf '%s\n' "$RACE" | head -4
trace_cmd "BORROW_URI=loans/borrow-unguarded python3 scripts/race.py borrow 10   (the 10 rounds of two members)"; trace_answer "$(printf '%s\n' "$RACE" | head -4)
...
$BAD of 10 rounds did not have exactly one winner"
echo "   rounds without exactly one winner: $BAD of 10"
[ "$BAD" -gt 0 ] && echo "  ok   the race catches an unguarded borrow (a copy lent twice)" || { echo "  FAIL the race never caught a double loan"; FAILS=$((FAILS + 1)); }

step "A3. delete the experiment's rows, put the guard back, delete the definition (admin: the builder role cannot)"
sqli "$DB" postgres "DELETE FROM reminders WHERE loan_id > $LAST_LOAN; DELETE FROM loans WHERE id > $LAST_LOAN; DELETE FROM copies WHERE id > $LAST_COPY"
sqli "$DB" postgres "CREATE UNIQUE INDEX uq_open_loan_per_copy ON loans (copy_id) WHERE status = 'out'"
OUT=$(mcp call delete_definition "{\"definition_id\": \"$DEF\"}" 2>&1 || true)
case $OUT in *'"isError": true'*) echo "  ok   delete_definition over MCP is refused for the builder role  $(printf '%s' "$OUT" | mask | cut -c1-150)" ;; *) echo "  note delete_definition over MCP: $(printf '%s' "$OUT" | mask | cut -c1-150)" ;; esac
req DELETE "$D/$DEF" "${ADMIN[@]}"
expect "DELETE /minimal/rest/definition/v1 (loans/borrow-unguarded, as admin)" 200
coverage "the negative control (borrow)" "MCP + REST" "create_definition (MCP), DELETE /rest/definition/v1 (admin)" "proves the race harness can fail: with the open-loan unique index off, the unguarded borrow lends a copy twice"

step "B1. switch the database's guards off for the run, then register the unguarded reminder in the reminders project"
MCP_TOKEN_FILE=$STATE/builder_reminders_token; rm -f "$STATE/builder_reminders_token.session"
mcp start-session "Chain builder (reminders)" "the unguarded reminder experiment" >/dev/null 2>&1 || true
LAST_REM=$(sql_value "SELECT coalesce(max(id), 0) FROM reminders" "$DB")
LAST_LOAN=$(sql_value "SELECT coalesce(max(id), 0) FROM loans" "$DB")
LAST_COPY=$(sql_value "SELECT coalesce(max(id), 0) FROM copies" "$DB")
sqli "$DB" postgres "DROP INDEX uq_reminder_per_loan; ALTER TABLE reminders DISABLE TRIGGER reminders_limit_agent"
mcp_ok "create_definition (reminders/record-unguarded)" create_definition "$(render reminders-record-unguarded.yaml | yaml_doc)"
DEF=$(jmcp definition_id); DEF_B=$DEF

step "B2. race two callers against it, 10 rounds"
RACE=$(REMIND_URI=reminders/record-unguarded python3 "$ROOT/scripts/race.py" remind 10 2>&1) || true
printf '%s\n' "$RACE" >> "$ROOT/docs/race-unguarded.out.txt"
BAD=$(count_bad "$RACE")
printf '%s\n' "$RACE" | head -4
trace_cmd "REMIND_URI=reminders/record-unguarded python3 scripts/race.py remind 10"; trace_answer "$(printf '%s\n' "$RACE" | head -4)
...
$BAD of 10 rounds did not have exactly one winner"
echo "   rounds without exactly one winner: $BAD of 10"
[ "$BAD" -gt 0 ] && echo "  ok   the race catches an unguarded reminder (a member reminded twice)" || { echo "  FAIL the race never caught a double reminder"; FAILS=$((FAILS + 1)); }

step "B3. delete the definition, remove the experiment's rows, put the database's guards back"
req DELETE "$D/$DEF" "${SUP[@]}"
expect "DELETE /minimal/rest/definition/v1 (reminders/record-unguarded, as admin)" 200
sqli "$DB" postgres "DELETE FROM reminders WHERE id > $LAST_REM; DELETE FROM loans WHERE id > $LAST_LOAN; DELETE FROM copies WHERE id > $LAST_COPY"
sqli "$DB" postgres "CREATE UNIQUE INDEX uq_reminder_per_loan ON reminders (loan_id); ALTER TABLE reminders ENABLE TRIGGER reminders_limit_agent"
echo "  ok   the reminder unique index and the reminder login's trigger are back"
psql_try lib_agent_act "$DB" "INSERT INTO reminders (loan_id, recorded_by) VALUES (2, 'lib_agent_act')"
BODY=$OUT; has "a reminder is only for an overdue open loan"
coverage "the negative control (reminder)" "MCP + REST" "create_definition (MCP), DELETE /rest/definition/v1 (admin)" "proves the harness can fail: with the DB guards off, the unguarded reminder writes twice"

finish
