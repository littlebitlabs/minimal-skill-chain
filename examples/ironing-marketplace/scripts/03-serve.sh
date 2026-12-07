#!/usr/bin/env bash
# Chain step 3 - Serve: every indexed object is already an endpoint; nothing was coded.
. "$(dirname "$0")/lib.sh"
chapter "Chapter 3 - Serve"
AUTO="$M/minimal/api/rest/auto/v1/iron/mkt/pg/$DB"
SYS="$M/minimal/system/api/v1"
ids() { printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))'; }

step "1. read the providers as the administrator: the five headers say who is calling"
req GET "$AUTO/providers?ps=3&pg=0&oy=id.as" "${ADMIN[@]}"
expect "GET .../providers?ps=3&pg=0&oy=id.as" 200; has '"name":"Pia Press"'
coverage "read as an audience (direct channel)" "REST (semantic)" "GET /api/rest/auto/v1/..." "the direct channel IS the Auto API; MCP reads are the agent channel (chapter 6)"

step "2. paging is mandatory"
req GET "$AUTO/customers?ps=3&pg=0&oy=id.as&fc=id" "${ADMIN[@]}"; expect "page 0 of 3" 200; same "page 0 ids" "$(ids)" "cara carl cleo"
req GET "$AUTO/customers?ps=3&pg=1&oy=id.as&fc=id" "${ADMIN[@]}"; expect "page 1 of 3" 200; same "page 1 ids" "$(ids)" "cody"
req GET "$AUTO/customers?ps=3&pg=2&oy=id.as&fc=id" "${ADMIN[@]}"; expect "page past the data" 200; same "page 2" "$BODY" "[]"
req GET "$AUTO/customers" "${ADMIN[@]}"; expect "GET .../customers without paging" 406; has 'must use PAGINATION'

step "3. choose columns, order and filter"
req GET "$AUTO/providers?ps=5&pg=0&fc=id,name&oy=id.ds&kind=eq.shop" "${ADMIN[@]}"
expect "GET the shops, last id first" 200; same "the shops" "$(ids)" "priya paul"

step "4. the same rows in four formats"
Q="$AUTO/providers?ps=2&pg=0&oy=id.as&fc=id,name"
req GET "$Q&format=csv" "${ADMIN[@]}";  expect "as csv" 200;  has 'name'
req GET "$Q&format=json" "${ADMIN[@]}"; expect "as json" 200; has '"id":"paul"'
req GET "$Q&format=xml" "${ADMIN[@]}";  expect "as xml" 200;  has '<rows><row>'
req GET "$Q&format=yaml" "${ADMIN[@]}"; expect "as yaml" 200; has 'id: paul'

step "5. a write is refused on a fresh table: only the direct read is open"
as cara customer
req POST "$AUTO/providers" "${FIVE[@]}" -d '[{"id": "x", "name": "x", "phone": "x", "kind": "shop", "lat": 0, "lng": 0, "radius_km": 1}]'
expect "POST .../providers as cara (a customer)" 403; has 'locked for create for every caller'

step "6. a single token instead of the five headers (read-only, minted by its owner)"
req POST "$SYS/access/token" "${FIVE[@]}" -d '{"name": "cara-app", "description": "Cara, the app", "roles": "customer", "key_type": "-r--", "token_type": "user", "expires_in_days": 7}'
expect "POST .../access/token (cara, read-only)" 201
state_put cara_token "$(jget access_token)"
coverage "an audience's token" "REST (semantic)" "POST /system/api/v1/access/token" "create_access_token mints for the CALLER; the builder cannot mint cara's token"
req GET "$AUTO/providers?ps=3&pg=0&oy=id.as&fc=id" -H "LB-Access-Token: $(state_get cara_token)"
expect "GET .../providers with the token only" 200; same "the token's rows" "$(ids)" "paul pia priya"
req POST "$AUTO/providers" -H "LB-Access-Token: $(state_get cara_token)" -H "Content-Type: application/json" -d '[{"id": "x"}]'
expect "POST .../providers with the read-only token" 401; has "key_type"

finish
