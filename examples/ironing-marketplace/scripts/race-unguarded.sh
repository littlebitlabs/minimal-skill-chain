#!/usr/bin/env bash
# The negative control: does scripts/race.py catch an action that is NOT safe? Each *-unguarded definition
# checks in one step and writes in the next - the shape that LOOKS right. The database's own guards are
# switched off for the run, so the definition alone is on trial, then put back.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/forms.sh"
chapter "Experiment - the same races without the guard"
D="$M/minimal/rest/definition/v1"
SUP=(-H "X-Org-Id: $ORG" -H "X-Project-Id: reminders" -H "X-Space-Id: $SPACE" -H "X-User-Id: ironing-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")
APP_DEFS="" RMD_DEF=""

# Fail closed: this script switches real guards off, so if anything stops it early they must still come back.
restore() {
  local d
  for d in $APP_DEFS; do curl -s -X DELETE "$D/$d" "${ADMIN[@]}" >/dev/null 2>&1 || true; done
  [ -z "$RMD_DEF" ] || curl -s -X DELETE "$D/$RMD_DEF" "${SUP[@]}" >/dev/null 2>&1 || true
  APP_DEFS="" RMD_DEF=""
  # race rows first: a unique index cannot come back over duplicates
  printf '%s\n' "DELETE FROM reminders WHERE order_id IN (SELECT id FROM orders WHERE customer_id = 'racecust');" \
    "DELETE FROM payments WHERE order_id IN (SELECT id FROM orders WHERE customer_id = 'racecust');" \
    "DELETE FROM orders WHERE customer_id = 'racecust';" "DELETE FROM providers WHERE id LIKE 'racer%';" \
    "DELETE FROM customers WHERE id = 'racecust';" \
    "CREATE UNIQUE INDEX IF NOT EXISTS uq_payment_per_order ON payments (order_id);" \
    "CREATE UNIQUE INDEX IF NOT EXISTS uq_reminder_per_order ON reminders (order_id);" \
    "ALTER TABLE orders ENABLE TRIGGER trg_order_provider_fixed;" \
    "ALTER TABLE reminders ENABLE TRIGGER trg_reminder_overdue_only;" | sql "$DB" >/dev/null 2>&1 || true
}
trap restore EXIT

step "1. switch the database's guards off, then register the four unguarded definitions"
sqli "$DB" postgres "DROP INDEX uq_payment_per_order; DROP INDEX uq_reminder_per_order; ALTER TABLE orders DISABLE TRIGGER trg_order_provider_fixed; ALTER TABLE reminders DISABLE TRIGGER trg_reminder_overdue_only;"
MCP_TOKEN_FILE=$STATE/builder_marketplace_token; rm -f "$MCP_TOKEN_FILE.session"
for d in orders-accept-unguarded orders-request-unguarded payments-record-unguarded; do
  mcp_ok "create_definition ($d)" create_definition "$(render $d | yaml_doc)"
  APP_DEFS="$APP_DEFS $(jmcp definition_id)"
done
MCP_TOKEN_FILE=$STATE/builder_reminders_token; rm -f "$MCP_TOKEN_FILE.session"
mcp_ok "create_definition (reminders-record-unguarded)" create_definition "$(render reminders-record-unguarded | yaml_doc)"
RMD_DEF=$(jmcp definition_id)

step "2. run the same five races against them: now a double win must appear"
RACE=$(python3 "$ROOT/scripts/race.py" --uri-suffix -unguarded accept limit request pay remind 2>&1) || true
printf '%s\n' "$RACE" > "$ROOT/docs/race-unguarded.out.txt"
trace_cmd "python3 scripts/race.py --uri-suffix -unguarded accept limit request pay remind"; trace_answer "$(printf '%s\n' "$RACE" | grep -E 'rounds had exactly one winner')"
for m in accept limit request pay remind; do
  BAD=$(printf '%s\n' "$RACE" | awk -v m="$m" '$1==m && $2=="round"{on=1;next} on && /-> not ok/{n++; on=0} on && /-> ok/{on=0} END{print n+0}')
  if [ "$BAD" -gt 0 ]; then echo "  ok   $m: $BAD of 10 rounds had more than one winner (the race can catch it)"
  else echo "  FAIL $m: the race never caught a double win"; FAILS=$((FAILS + 1)); fi
done

step "3. delete the experiment's definitions and rows, put every guard back, and prove it"
restore
sqlq "$DB" "SELECT count(*) FROM pg_indexes WHERE indexname IN ('uq_payment_per_order', 'uq_reminder_per_order')"; same "unique indexes back" "$OUT" "2"
sqlq "$DB" "SELECT count(*) FROM pg_trigger WHERE tgname IN ('trg_order_provider_fixed', 'trg_reminder_overdue_only') AND tgenabled = 'O'"; same "triggers enabled" "$OUT" "2"
psql_try iron_agent_act "$DB" "INSERT INTO reminders (order_id, recorded_by) VALUES (6, 'x')"; BODY=$OUT; has "a reminder is only for an overdue, undelivered order"
as pia provider; req POST "$R/orders/accept-unguarded?version=1" "${FIVE[@]}" -d '{"order_id": 1}'
same "the unguarded accept is gone" "$([ "$CODE" = 201 ] && echo still-there || echo gone)" "gone"
coverage "the negative control" "MCP + REST" "create_definition (MCP), DELETE /rest/definition/v1 (admin)" "proves the race harness can fail; deleting a definition needs the project's delete role"

finish
