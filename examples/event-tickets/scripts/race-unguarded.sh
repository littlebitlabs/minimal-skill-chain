#!/usr/bin/env bash
# An experiment, not a chapter: does the race in scripts/race.py catch a call that is NOT safe?
# Part A: definitions/orders-buy-unguarded.yaml (read the seat in one step, write in the next): two fans, 10 rounds.
# Part B: definitions/orders-refund-unguarded.yaml (the refund the same way, in the agent's project): two callers, 10 rounds.
# In BOTH parts the database's own guards are switched off for the run (part A: the unique index on orders per
# seat; part B: the unique index on refunds, and the refund login's two triggers), so the definition alone is
# on trial, and put back afterwards. With them on, even these versions cannot sell or pay twice.
# Definitions are registered over MCP (the builder) and deleted over REST (admin: deleting a definition needs
# the project's delete role, which the builder role does not hold - a coverage finding).
. "$(dirname "$0")/lib.sh"
chapter "Experiment - the same races without the guard"
D="$M/minimal/rest/definition/v1"
SUP=(-H "X-Org-Id: $ORG" -H "X-Project-Id: care" -H "X-Space-Id: $SPACE" -H "X-User-Id: tix-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")
render() { sed -e "s#__BOX_APP_PASSWORD__#$(state_get box_app_password)#" -e "s#__AGENT_REFUND_PASSWORD__#$(state_get agent_refund_password)#" "$ROOT/definitions/$1"; }
yaml_doc() { python3 -c 'import json, sys; print(json.dumps({"document": sys.stdin.read()}))'; }
count_bad() { printf '%s\n' "$1" | grep -c -- '-> not ok' || true; }

step "A1. switch the database's guard off (the unique index on orders per seat), then register the unguarded buy over MCP"
MCP_TOKEN_FILE=$STATE/builder_box_token; rm -f "$STATE/builder_box_token.session"
mcp start-session "Chain builder" "the unguarded experiment" >/dev/null 2>&1 || true
LAST_ORDER=$(sql_value "SELECT coalesce(max(id), 0) FROM orders" "$DB")
LAST_SEAT=$(sql_value "SELECT coalesce(max(id), 0) FROM seats" "$DB")
sqli "$DB" postgres "DROP INDEX orders_one_per_seat"
mcp_ok "create_definition (orders/buy-unguarded)" create_definition "$(render orders-buy-unguarded.yaml | yaml_doc)"
DEF=$(jmcp definition_id)

step "A2. race two fans against it, 10 rounds"
RACE=$(BUY_URI=orders/buy-unguarded python3 "$ROOT/scripts/race.py" buy 10 2>&1 | sed '/round 11,/,$d') || true
printf '%s\n' "$RACE" > "$ROOT/docs/race-unguarded.out.txt"
BAD=$(count_bad "$RACE")
printf '%s\n' "$RACE" | head -4
trace_cmd "BUY_URI=orders/buy-unguarded python3 scripts/race.py buy 10   (the 10 rounds of two fans)"; trace_answer "$(printf '%s\n' "$RACE" | head -4)
...
$BAD of 10 rounds did not have exactly one winner"
echo "   rounds without exactly one winner: $BAD of 10"
[ "$BAD" -gt 0 ] && echo "  ok   the race catches an unguarded buy (a seat sold twice)" || { echo "  FAIL the race never caught a double sale"; FAILS=$((FAILS + 1)); }

step "A3. delete the experiment's rows, put the guard back, delete the definition (admin: the builder role cannot)"
sqli "$DB" postgres "DELETE FROM payments WHERE order_id > $LAST_ORDER; DELETE FROM orders WHERE id > $LAST_ORDER; DELETE FROM seats WHERE id > $LAST_SEAT"
sqli "$DB" postgres "CREATE UNIQUE INDEX orders_one_per_seat ON orders (seat_id)"
req DELETE "$D/$DEF" "${ADMIN[@]}"
expect "DELETE /minimal/rest/definition/v1 (orders/buy-unguarded, as admin)" 200
coverage "the negative control (buy)" "MCP + REST" "create_definition (MCP), DELETE /rest/definition/v1 (admin)" "proves the race harness can fail: with the per-seat unique index off, the unguarded buy sells a seat twice. delete_definition over MCP is refused for the builder role (needs the project delete role); deleted over REST as admin"

step "B1. switch the database's guards off for the run, then register the unguarded refund in the care project"
MCP_TOKEN_FILE=$STATE/builder_care_token; rm -f "$STATE/builder_care_token.session"
mcp start-session "Chain builder (care)" "the unguarded refund experiment" >/dev/null 2>&1 || true
LAST=$(sql_value "SELECT coalesce(max(id), 0) FROM payments" "$DB")
sqli "$DB" postgres "DROP INDEX payments_one_refund_per_order; ALTER TABLE orders DISABLE TRIGGER orders_limit_agent_refund; ALTER TABLE payments DISABLE TRIGGER payments_limit_agent_refund"
mcp_ok "create_definition (orders/refund-unguarded)" create_definition "$(render orders-refund-unguarded.yaml | yaml_doc)"
DEF=$(jmcp definition_id)

step "B2. race two callers against it, 10 rounds"
RACE=$(REFUND_URI=orders/refund-unguarded python3 "$ROOT/scripts/race.py" refund 10 2>&1) || true
printf '%s\n' "$RACE" >> "$ROOT/docs/race-unguarded.out.txt"
BAD=$(count_bad "$RACE")
printf '%s\n' "$RACE" | head -4
trace_cmd "REFUND_URI=orders/refund-unguarded python3 scripts/race.py refund 10"; trace_answer "$(printf '%s\n' "$RACE" | head -4)
...
$BAD of 10 rounds did not have exactly one winner"
echo "   rounds without exactly one winner: $BAD of 10"
[ "$BAD" -gt 0 ] && echo "  ok   the race catches an unguarded refund" || { echo "  FAIL the race never caught a double refund"; FAILS=$((FAILS + 1)); }

step "B3. delete the definition, remove the experiment's extra refunds, put the database's guards back"
req DELETE "$D/$DEF" "${SUP[@]}"
expect "DELETE /minimal/rest/definition/v1 (orders/refund-unguarded, as admin)" 200
sqli "$DB" postgres "DELETE FROM payments WHERE kind = 'refund' AND id > $LAST"
sqli "$DB" postgres "CREATE UNIQUE INDEX payments_one_refund_per_order ON payments (order_id) WHERE kind = 'refund'; ALTER TABLE orders ENABLE TRIGGER orders_limit_agent_refund; ALTER TABLE payments ENABLE TRIGGER payments_limit_agent_refund"
echo "  ok   the unique index on refunds and the refund login's two triggers are back"
coverage "the negative control (refund)" "MCP + REST" "create_definition (MCP), DELETE /rest/definition/v1 (admin)" "proves the harness can fail: with the DB guards off, the unguarded refund pays twice"

finish
