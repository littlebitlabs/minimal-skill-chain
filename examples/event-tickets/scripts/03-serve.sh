#!/usr/bin/env bash
# Chain step 3 - Serve: every indexed object is already an endpoint; nothing was coded. Paging, columns,
# order, filters, four formats, and one token in place of the five headers. Reads on the direct channel are
# the point of this chapter, so they are REST by meaning (the agent channel gets its turn in chapter 6).
. "$(dirname "$0")/lib.sh"
chapter "Chapter 3 - Serve"
AUTO="$M/minimal/api/rest/auto/v1/tix/box/pg/$DB"
SYS="$M/minimal/system/api/v1"

step "1. read the catalogue as the builder: the five headers say who is calling"
req GET "$AUTO/events?ps=3&pg=0&oy=id.as" "${ADMIN[@]}"
expect "GET .../events?ps=3&pg=0&oy=id.as" 200; has '"name":"Jazz Evening"'
coverage "read as an audience (direct channel)" "REST (semantic)" "GET /api/rest/auto/v1/..." "the direct channel IS the Auto API; MCP reads are the agent channel (chapter 6)"

step "2. paging is mandatory: two to a page, the page past the data is empty, no paging is refused"
req GET "$AUTO/events?ps=2&pg=0&oy=id.as&fc=id" "${ADMIN[@]}"
expect "GET .../events page 0 of 2" 200; same "page 0 ids" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))')" "1 2"
req GET "$AUTO/events?ps=2&pg=1&oy=id.as&fc=id" "${ADMIN[@]}"
expect "GET .../events page 1 of 2" 200; same "page 1 ids" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))')" "3"
req GET "$AUTO/events?ps=2&pg=2&oy=id.as&fc=id" "${ADMIN[@]}"
expect "GET .../events page 2 of 2 (past the data)" 200; same "page 2" "$BODY" "[]"
req GET "$AUTO/events" "${ADMIN[@]}"
expect "GET .../events without paging" 406; has 'must use PAGINATION'

step "3. choose columns, order and filter: fc, oy, and venue=eq.River Hall"
req GET "$AUTO/events?ps=5&pg=0&fc=id,name,price_cents&oy=price_cents.as&venue=eq.River%20Hall" "${ADMIN[@]}"
expect "GET .../events at River Hall, cheapest first" 200
same "the River Hall events, by price" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))')" "3 1"

step "4. the same rows in four formats"
req GET "$AUTO/events?ps=2&pg=0&oy=id.as&fc=id,venue&format=csv" "${ADMIN[@]}";  expect "GET .../events as csv" 200;  has 'id,venue'
req GET "$AUTO/events?ps=2&pg=0&oy=id.as&fc=id,venue&format=json" "${ADMIN[@]}"; expect "GET .../events as json" 200; has '[{"id":1'
req GET "$AUTO/events?ps=2&pg=0&oy=id.as&fc=id,venue&format=xml" "${ADMIN[@]}";  expect "GET .../events as xml" 200;  has '<rows><row>'
req GET "$AUTO/events?ps=2&pg=0&oy=id.as&fc=id,venue&format=yaml" "${ADMIN[@]}"; expect "GET .../events as yaml" 200; has '- id: 1'

step "5. a write is refused on a fresh table: only the direct read is open"
as ollie organiser
req POST "$AUTO/events" "${FIVE[@]}" -d '[{"id": null, "organiser_id": "ollie", "name": "Pop-up", "venue": "Yard", "starts_at": "2026-12-20T18:00:00Z", "price_cents": 900}]'
expect "POST .../events as ollie (an organiser)" 403; has 'insufficient permissions'

step "6. a single token instead of the five headers (read-only; minted by its owner, so the audience's own REST call)"
as ana fan
req POST "$SYS/access/token" "${FIVE[@]}" -d '{"name": "ana-app", "description": "Ana, ticket app", "roles": "fan", "key_type": "-r--", "token_type": "user", "expires_in_days": 7}'
expect "POST .../access/token (ana, read-only)" 201
state_put ana_token "$(jget access_token)"
coverage "an audience's token" "REST (semantic)" "POST /system/api/v1/access/token" "create_access_token mints for the CALLER; the builder cannot mint ana's token"
req GET "$AUTO/events?ps=3&pg=0&oy=id.as&fc=id" -H "LB-Access-Token: $(state_get ana_token)"
expect "GET .../events with the token only" 200; same "the token's rows" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))')" "1 2 3"
req POST "$AUTO/events" -H "LB-Access-Token: $(state_get ana_token)" -H "Content-Type: application/json" -d '[{"id": null, "organiser_id": "ollie", "name": "x", "venue": "y", "starts_at": "2026-12-20T18:00:00Z", "price_cents": 1}]'
expect "POST .../events with the read-only token" 401; has "key_type"

finish
