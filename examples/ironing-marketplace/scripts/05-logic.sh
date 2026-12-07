#!/usr/bin/env bash
# Chain step 5 - Logic: the moments that matter are more than a row. Each is one YAML definition: who may
# call, and ordered SQL/Lua steps that succeed or fail together. Registered over MCP.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/forms.sh"
chapter "Chapter 5 - Logic"
APP="accounts-register-customer accounts-register-provider accounts-update-customer accounts-update-provider settings-update
     orders-request orders-accept orders-pickup orders-pressed orders-deliver orders-confirm payments-record"
row() { sqlq "$DB" "$1"; }

step "1. guards in the database: one payment per order, one reminder per order, the winner cannot be replaced"
if [ -z "$(sql_value "SELECT 1 FROM pg_trigger WHERE tgname = 'trg_order_provider_fixed'" "$DB")" ]; then
  sqlf "$DB" iron_owner db/guards.sql
else
  echo "  ok   guards already in place (re-run); kept"
fi

step "2. register the twelve actions of the app over MCP (the body is the YAML document itself)"
for d in $APP; do
  mcp_ok "create_definition ($d)" create_definition "$(render "$d" | yaml_doc)"
done
coverage "register the app's definitions" "MCP" "create_definition" ""

step "3. sign up: a new customer and a new provider, 2.2 km apart"
CHAD='{"name": "Chad", "phone": "+00 90000 00009", "address": "9 North Road", "lat": 13.10, "lng": 77.59, "id": "cara", "caller": "cara"}'
act chad customer accounts/register-customer "$CHAD"
expect "register-customer as chad (the body also claims to be cara)" 201
row "SELECT id || ' ' || name FROM customers WHERE name = 'Chad'"; same "the account belongs to the caller, not the body" "$OUT" "chad Chad"
act chad customer accounts/register-customer "$CHAD"; expect "register-customer again" 424; has 'already registered'
PETE='{"name": "Pete Presses", "phone": "+00 80000 00009", "kind": "ironman", "lat": 13.12, "lng": 77.59, "radius_km": 3, "price_per_piece": 0}'
act pete provider accounts/register-provider "$(merge "$PETE" '{"radius_km": 50}')"; expect "register-provider with a radius above the platform maximum" 424
act pete provider accounts/register-provider "$PETE"; expect "register-provider as pete" 201
act xena customer accounts/register-customer '{"name": "x", "phone": "x", "address": "x", "lat": 89, "lng": 0}'
expect "a latitude near the pole, refused by the database" 424; has 'customers_lat_check'

step "4. ask for a pickup: pieces and the most you will pay; fee and address come from the database"
act chad customer orders/request '{"piece_count": 5, "price_cap": 15, "pickup_fee": 99, "customer_id": "cara", "lat": 0}'
expect "orders/request as chad (the body also sends a fee, another customer and a location)" 201
A=$(jget 0.order_id)
row "SELECT customer_id || ' ' || pickup_fee || ' ' || address FROM orders WHERE id = $A"; same "owner, fee and address on the order" "$OUT" "chad 0.00 9 North Road"
BEFORE=$(sql_value "SELECT count(*) FROM orders" "$DB")
act chad customer orders/request '{"piece_count": 0, "price_cap": 15}';   expect "zero pieces" 424
act chad customer orders/request '{"piece_count": 500, "price_cap": 15}'; expect "more pieces than the platform allows" 424
act chad customer orders/request '{"piece_count": 5, "price_cap": 1}';    expect "a price cap below the platform minimum" 424
act nobody customer orders/request '{"piece_count": 5, "price_cap": 15}'; expect "a caller who never signed up" 424
row "SELECT count(*) FROM orders"; same "the refused calls wrote nothing" "$OUT" "$BEFORE"
act chad customer orders/request '{"piece_count": 3, "price_cap": 15}'; expect "a second open order" 201; B=$(jget 0.order_id)
act chad customer orders/request '{"piece_count": 2, "price_cap": 15}'; expect "a third open order" 201; C=$(jget 0.order_id)
act chad customer orders/request '{"piece_count": 2, "price_cap": 15}'; expect "a fourth (the platform limit is 3)" 424; has 'too many open orders'

step "5. who is offered it: inside the radius, within the price cap, switched on and open"
same "pete is offered chad's three" "$(offered pete)" "$A $B $C"
act pia provider orders/accept "{\"order_id\": $A}"; expect "pia, far outside her radius, accepts" 424
act pete provider accounts/update-provider "$(provider_form pete '{"price_per_piece": 25}')"; expect "pete raises his price to 25" 201
same "offered at 25 against a cap of 15" "$(offered pete)" ""
act pete provider orders/accept "{\"order_id\": $A}"; expect "accept above the customer's cap" 424
act pete provider accounts/update-provider "$(provider_form pete '{"price_per_piece": 0, "accepting": false}')"; expect "pete back to the default price, switched off" 201
same "offered while switched off" "$(offered pete)" ""
LATER=$(python3 -c 'import datetime as d; n=d.datetime.now(d.timezone.utc); print((n+d.timedelta(hours=2)).strftime("%H:%M"), (n+d.timedelta(hours=3)).strftime("%H:%M"))')
act pete provider accounts/update-provider "$(provider_form pete "{\"accepting\": true, \"opens_at\": \"${LATER% *}\", \"closes_at\": \"${LATER#* }\"}")"; expect "pete opens only later today" 201
same "offered while closed" "$(offered pete)" ""
act pete provider accounts/update-provider "$(provider_form pete '{"opens_at": "", "closes_at": ""}')"; expect "pete open at all hours again" 201
same "offered again" "$(offered pete)" "$A $B $C"

step "6. the platform's limits win over anything a provider stored, from the next call on"
act omar operator settings/update "$(settings_form '{"max_radius_km": 2}')"; expect "the operator lowers the maximum radius to 2 km" 201
same "pete stored 3 km; offered 2.2 km away" "$(offered pete)" ""
act pete provider orders/accept "{\"order_id\": $A}"; expect "accept beyond the platform radius" 424
act omar operator settings/update "$(settings_form '{"max_radius_km": 20}')"; expect "maximum radius back to 20" 201
act omar operator settings/update "$(settings_form '{"timezone": "Mars/Base"}')"; expect "an unknown time zone" 424; has 'unknown time zone'
act omar operator settings/update "$(settings_form '{"min_pieces": 9, "max_pieces": 2}')"
expect "a minimum above the maximum, refused by the database" 424; has 'violates check constraint'

step "7. distances are coarse on purpose: moving inside a 1 km cell changes nothing"
near() { as chad customer; req GET "$AUTO/providers_near_me?ps=5&pg=0&oy=id.as&fc=id,distance_km,price_per_piece" "${FIVE[@]}"; printf '%s' "$BODY"; }
BEFORE_NEAR=$(near)
act chad customer accounts/update-customer "$(merge "$CHAD" '{"lat": 13.1004}')"; expect "chad moves 40 metres" 201
same "providers near chad, unchanged" "$(near)" "$BEFORE_NEAR"

step "8. one provider takes it; the price is theirs, the address appears now"
act pete provider orders/accept "{\"order_id\": $A, \"price_per_piece\": 1}"; expect "pete accepts order $A (the body sends a price of 1)" 201; has '"address":"9 North Road"'
row "SELECT status || ' ' || provider_id || ' ' || price_per_piece FROM orders WHERE id = $A"; same "status, winner, agreed price" "$OUT" "accepted pete 10.00"
act pete provider orders/accept "{\"order_id\": $A}"; expect "accept the same order again" 424; has 'already taken'
act omar operator settings/update "$(settings_form '{"max_active_jobs_per_provider": 1}')"; expect "the operator lowers the job limit to 1" 201
act pete provider accounts/update-provider "$(provider_form pete '{"max_active_jobs": 99}')"; expect "pete stores a limit of 99" 201
same "pete holds one job: offered nothing, whatever he stored" "$(offered pete)" ""
act omar operator settings/update "$(settings_form '{"max_active_jobs_per_provider": 5, "default_price_per_piece": 11}')"; expect "limit back to 5, default price up to 11" 201
same "pete is offered the other two again" "$(offered pete)" "$B $C"
row "SELECT price_per_piece FROM orders WHERE id = $A"; same "the accepted order keeps its price" "$OUT" "10.00"
act omar operator settings/update "$(settings_form '{"default_price_per_piece": 10}')"; expect "default price back to 10" 201

step "9. all or nothing: a failing later step undoes the claim (a what-if copy of accept with one bad step)"
WHATIF=$(render orders-accept | python3 -c '
import sys
y = sys.stdin.read().replace("uri: orders/accept", "uri: orders/accept-whatif")
bad = "  - lua: boom\n    code: |\n      function min_main() error(\"a later step failed\") end\n    omit: true\n"
i = y.rindex("  - sql: >-")
print(y[:i] + bad + y[i:], end="")')
mcp_ok "create_definition (orders/accept-whatif)" create_definition "$(printf '%s' "$WHATIF" | yaml_doc)"
WHATIF_ID=$(jmcp definition_id)
act pete provider orders/accept-whatif "{\"order_id\": $B}"; expect "accept, then a later step fails" 424; has 'a later step failed'
row "SELECT status || ' ' || coalesce(provider_id, '-') FROM orders WHERE id = $B"; same "order $B afterwards (the claim was rolled back)" "$OUT" "requested -"
req DELETE "$M/minimal/rest/definition/v1/$WHATIF_ID" "${ADMIN[@]}"; expect "delete the what-if (admin)" 200

step "10. the steps in order, each by the right person, with counts that must match"
act pete provider orders/pressed "{\"order_id\": $A}";  expect "press before pickup" 424
act paul provider orders/pickup "{\"order_id\": $A, \"piece_count\": 6}"; expect "pickup by a provider who did not win" 424
act pete provider orders/pickup "{\"order_id\": $A, \"piece_count\": 6}"; expect "pickup: the count at the door is 6" 201
act pete provider orders/pressed "{\"order_id\": $A}";  expect "pressed" 201
act pete provider payments/record "{\"order_id\": $A}"; expect "record cash before the customer confirms" 424
act pete provider orders/deliver "{\"order_id\": $A, \"piece_count\": 5}"; expect "deliver 5 of 6" 424; has 'does not match'
act pete provider orders/deliver "{\"order_id\": $A, \"piece_count\": 6}"; expect "deliver 6 of 6" 201
act carl customer orders/confirm "{\"order_id\": $A, \"piece_count\": 6}"; expect "another customer confirms" 424
act chad customer orders/confirm "{\"order_id\": $A, \"piece_count\": 5}"; expect "the customer counts 5" 424
act chad customer orders/confirm "{\"order_id\": $A, \"piece_count\": 6}"; expect "the customer counts 6 and confirms" 201; has '"status":"completed"'

step "11. the ledger: one payment, the amount computed here"
act pete provider payments/record "{\"order_id\": $A, \"amount\": 1}"; expect "record cash (the body sends amount 1)" 201; has '"amount":60,'
act pete provider payments/record "{\"order_id\": $A}"; expect "record cash again" 424; has 'already paid'
row "SELECT count(*) || ' ' || sum(amount) FROM payments WHERE order_id = $A"; same "payments for order $A" "$OUT" "1 60.00"

step "12. the wrong role cannot call it"
act chad customer orders/accept "{\"order_id\": $B}"; expect "a customer calls accept" 403
act pete provider settings/update "$(settings_form)";  expect "a provider calls settings/update" 403
act pete provider orders/confirm "{\"order_id\": $A, \"piece_count\": 6}"; expect "a provider calls confirm" 403

step "13. the database holds the line on its own, and the app's login can do little else"
psql_try iron_app "$DB" "UPDATE orders SET provider_id = 'paul' WHERE id = $A"; BODY=$OUT; has "an order keeps the provider who won it"
psql_try iron_app "$DB" "UPDATE orders SET received_count = 2 WHERE id = $A";   BODY=$OUT; has "received_matches_pickup"
psql_try iron_app "$DB" "DELETE FROM orders WHERE id = $A";                     BODY=$OUT; has "permission denied for table orders"
psql_try iron_app "$DB" "SELECT * FROM reminders";                              BODY=$OUT; has "permission denied for table reminders"

step "14. the races: many callers at the same instant, exactly one winner (scripts/race.py)"
RACE=$(python3 "$ROOT/scripts/race.py" accept limit request pay 2>&1) || true
printf '%s\n' "$RACE" > "$ROOT/docs/race.out.txt"
printf '%s\n' "$RACE" | grep -E "rounds had exactly one winner|not ok" || true
trace_cmd "python3 scripts/race.py accept limit request pay"; trace_answer "$(printf '%s\n' "$RACE" | grep -E 'rounds had exactly one winner')"
for m in accept limit request pay; do
  case $RACE in *"$m: 10 of 10 rounds had exactly one winner"*) echo "  ok   $m: 10 of 10 rounds had exactly one winner" ;;
    *) echo "  FAIL $m: a round did not have exactly one winner (docs/race.out.txt)"; FAILS=$((FAILS + 1)) ;; esac
done
coverage "the races (simultaneous callers)" "REST (semantic)" "POST /api/rest/v1/..." "the racers are app callers on the direct channel, not the builder"

finish
