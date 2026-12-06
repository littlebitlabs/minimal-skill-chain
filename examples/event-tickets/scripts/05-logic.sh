#!/usr/bin/env bash
# Chain step 5 - Logic: buying a seat is more than a row. One definition (a YAML document): the call, who may
# make it, and ordered steps in SQL and Lua that succeed or fail together - claim the seat only if it is
# still open, price it from the event, write the order and its charge. Then: the caller cannot override who
# they are or what they pay, a refused call writes nothing, a failing later step undoes the claim, two fans
# at the same instant give exactly one winner, and the login the definitions run with can touch only what
# they need. Definitions are registered over MCP (the builder's session).
. "$(dirname "$0")/lib.sh"
chapter "Chapter 5 - Logic"
R="$M/minimal/api/rest/v1/tix/box"
render() { sed -e "s#__BOX_APP_PASSWORD__#$(state_get box_app_password)#" "$ROOT/definitions/$1"; }
state() { sqlq "$DB" "$1"; }
yaml_doc() { python3 -c 'import json, sys; print(json.dumps({"document": sys.stdin.read()}))'; }

step "1. guards in the database: CHECK constraints, and the unique indexes that hold whoever writes"
sqlf "$DB" tix_owner db/guards.sql
echo "  ok   CHECK constraints on states, statuses, kinds and amounts; one order per seat, one scan per order, one refund per order"

step "2. register the definitions over MCP (the body is the YAML document itself)"
mcp_ok "create_definition (orders/buy)" create_definition "$(render orders-buy.yaml | yaml_doc)"
has '"final_url": "tix/box/orders/buy"'
mcp_ok "create_definition (scans/record)" create_definition "$(render scans-record.yaml | yaml_doc)"
has '"final_url": "tix/box/scans/record"'
coverage "register the app's definitions" "MCP" "create_definition" "works, but identifiers.user_id must be the caller's own id (mcp:tix-builder): a definition whose user_id was tix-admin was refused 403 'can't create definition for another org'"

step "3. a fan buys a seat: the API exists now, with the rules you wrote"
as cy fan
req POST "$R/orders/buy?version=1" "${FIVE[@]}" -d '{"event_id": 2, "seat_no": "B2"}'
expect "POST /minimal/api/rest/v1/tix/box/orders/buy?version=1 as cy" 201; has '"charged_cents":2500'
state "SELECT fan_id || ' ' || status || ' ' || amount_cents FROM orders WHERE seat_id = 6"; same "the new order (fan, status, amount)" "$OUT" "cy paid 2500"
state "SELECT state FROM seats WHERE id = 6";                                                same "seat B2" "$OUT" "sold"
state "SELECT p.kind || ' ' || p.amount_cents FROM payments p JOIN orders o ON o.id = p.order_id WHERE o.seat_id = 6"; same "the charge" "$OUT" "charge 2500"

step "4. the caller cannot override who they are or what they pay"
as ana fan
req POST "$R/orders/buy?version=1" "${FIVE[@]}" -d '{"event_id": 3, "seat_no": "C1", "fan_id": "ben", "amount_cents": 1}'
expect "POST orders/buy with extra body keys fan_id: ben, amount_cents: 1" 201
state "SELECT fan_id || ' ' || amount_cents FROM orders WHERE seat_id = 8"; same "the order belongs to the caller at the event's price" "$OUT" "ana 1500"

step "5. a seat already sold, or an event that does not exist: 424, and nothing is written"
BEFORE=$(sql_value "SELECT count(*) FROM orders" "$DB")
as ben fan
req POST "$R/orders/buy?version=1" "${FIVE[@]}" -d '{"event_id": 1, "seat_no": "A1"}'
expect "POST orders/buy for A1 (sold in the seed)" 424; has 'seat is not open any more'
req POST "$R/orders/buy?version=1" "${FIVE[@]}" -d '{"event_id": 999, "seat_no": "Z9"}'
expect "POST orders/buy for an event that does not exist" 424
state "SELECT count(*) FROM orders"; same "orders in the table (the refused calls wrote nothing)" "$OUT" "$BEFORE"

step "6. the wrong role cannot call it"
as gus gate
req POST "$R/orders/buy?version=1" "${FIVE[@]}" -d '{"event_id": 1, "seat_no": "A3"}'
expect "POST orders/buy as gus (gate staff)" 403
as ana fan
req POST "$R/scans/record?version=1" "${FIVE[@]}" -d '{"order_id": 1, "event_id": 1}'
expect "POST scans/record as ana (a fan)" 403

step "7. all or nothing: the claim lands first, and a failing later check rolls it back"
as gus gate
req POST "$R/scans/record?version=1" "${FIVE[@]}" -d '{"order_id": 3, "event_id": 2}'
expect "POST scans/record as gus on order 3 (gia's event)" 424; has 'you do not staff this event'
state "SELECT status FROM orders WHERE id = 3"; same "order 3 afterwards (the claim was rolled back)" "$OUT" "paid"
state "SELECT count(*) FROM scans";             same "scans written" "$OUT" "0"

step "8. the gate at work: a valid scan lands, a second scan of the same ticket is refused"
req POST "$R/scans/record?version=1" "${FIVE[@]}" -d '{"order_id": 1, "event_id": 1}'
expect "POST scans/record as gus on order 1" 201; has '"staff_id":"gus"'
state "SELECT status FROM orders WHERE id = 1";                     same "order 1" "$OUT" "scanned"
state "SELECT staff_id FROM scans WHERE order_id = 1";              same "the scan record" "$OUT" "gus"
req POST "$R/scans/record?version=1" "${FIVE[@]}" -d '{"order_id": 1, "event_id": 1}'
expect "POST scans/record on order 1 again" 424; has 'not valid to scan'
as gia gate
req POST "$R/scans/record?version=1" "${FIVE[@]}" -d '{"order_id": 3, "event_id": 2}'
expect "POST scans/record as gia on order 3 (her event)" 201

step "9. two fans, one seat, the same instant: exactly one wins (scripts/race.py buy: 10 rounds of two, then 3 of three)"
RACE=$(python3 "$ROOT/scripts/race.py" buy 10 2>&1) || true
printf '%s\n' "$RACE" > "$ROOT/docs/race.out.txt"
printf '%s\n' "$RACE" | head -5; echo "   ..."; printf '%s\n' "$RACE" | tail -1
trace_cmd "python3 scripts/race.py buy 10"; trace_answer "$(printf '%s\n' "$RACE" | head -5)
...
$(printf '%s\n' "$RACE" | tail -1)"
case $RACE in *"13 of 13 rounds had exactly one winner"*) echo "  ok   13 of 13 rounds had exactly one winner" ;; *) echo "  FAIL a round did not have exactly one winner (docs/race.out.txt)"; FAILS=$((FAILS + 1)) ;; esac
coverage "the race (simultaneous fans)" "REST (semantic)" "POST /api/rest/v1/.../orders/buy" "the racers are app callers on the direct channel, not the builder"

step "10. the login's limits are the database's: box_app cannot read notes, edit a payment, or delete"
psql_try box_app "$DB" "SELECT * FROM internal_notes"
BODY=$OUT; has "permission denied for table internal_notes"
psql_try box_app "$DB" "UPDATE payments SET amount_cents = 1 WHERE kind = 'payout'"
BODY=$OUT; has "permission denied for table payments"
psql_try box_app "$DB" "DELETE FROM orders WHERE id = 1"
BODY=$OUT; has "permission denied for table orders"
echo "   a step that touches anything else fails inside Postgres, whatever the YAML says"

finish
