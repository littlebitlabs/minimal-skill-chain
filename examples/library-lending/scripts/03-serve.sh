#!/usr/bin/env bash
# Chain step 3 - Serve: every indexed object is already an endpoint; nothing was coded. Paging, columns,
# order, filters, four formats, and one token in place of the five headers. Reads on the direct channel are
# the point of this chapter, so they are REST by meaning (the agent channel gets its turn in chapter 6).
. "$(dirname "$0")/lib.sh"
chapter "Chapter 3 - Serve"
AUTO="$M/minimal/api/rest/auto/v1/lib/lend/pg/$DB"
SYS="$M/minimal/system/api/v1"

step "1. read the catalogue as the builder: the five headers say who is calling"
req GET "$AUTO/books?ps=3&pg=0&oy=id.as" "${ADMIN[@]}"
expect "GET .../books?ps=3&pg=0&oy=id.as" 200; has '"title":"Invisible Cities"'
coverage "read as an audience (direct channel)" "REST (semantic)" "GET /api/rest/auto/v1/..." "the direct channel IS the Auto API; MCP reads are the agent channel (chapter 6)"

step "2. paging is mandatory: two to a page, the page past the data is empty, no paging is refused"
req GET "$AUTO/books?ps=2&pg=0&oy=id.as&fc=id" "${ADMIN[@]}"
expect "GET .../books page 0 of 2" 200; same "page 0 ids" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))')" "1 2"
req GET "$AUTO/books?ps=2&pg=1&oy=id.as&fc=id" "${ADMIN[@]}"
expect "GET .../books page 1 of 2" 200; same "page 1 ids" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))')" "3"
req GET "$AUTO/books?ps=2&pg=2&oy=id.as&fc=id" "${ADMIN[@]}"
expect "GET .../books page 2 of 2 (past the data)" 200; same "page 2" "$BODY" "[]"
req GET "$AUTO/books" "${ADMIN[@]}"
expect "GET .../books without paging" 406; has 'must use PAGINATION'

step "3. choose columns, order and filter: fc, oy, and author=eq.Ursula K. Le Guin"
req GET "$AUTO/books?ps=5&pg=0&fc=id,title&oy=id.ds&author=eq.Ursula%20K.%20Le%20Guin" "${ADMIN[@]}"
expect "GET .../books by Le Guin, newest id first" 200
same "the Le Guin books, descending" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))')" "3 1"

step "4. the same rows in four formats"
req GET "$AUTO/books?ps=2&pg=0&oy=id.as&fc=id,title&format=csv" "${ADMIN[@]}";  expect "GET .../books as csv" 200;  has 'id'
req GET "$AUTO/books?ps=2&pg=0&oy=id.as&fc=id,title&format=json" "${ADMIN[@]}"; expect "GET .../books as json" 200; has '[{"id":1'
req GET "$AUTO/books?ps=2&pg=0&oy=id.as&fc=id,title&format=xml" "${ADMIN[@]}";  expect "GET .../books as xml" 200;  has '<rows><row>'
req GET "$AUTO/books?ps=2&pg=0&oy=id.as&fc=id,title&format=yaml" "${ADMIN[@]}"; expect "GET .../books as yaml" 200; has '- id: 1'

step "5. a write is refused on a fresh table: only the direct read is open"
as lena librarian
req POST "$AUTO/books" "${FIVE[@]}" -d '[{"id": null, "title": "Pop-up Pamphlet", "author": "Nobody", "isbn": "000-0000000000"}]'
# DIVERGENCE from 0.62.13: the mask gate answers first on 0.69.2. A fresh table's refusal says
# "locked for create for every caller" instead of "insufficient permissions ... got [role]"; the role
# message appears only once the verb is OPEN and the caller's role is not in the template (see govern).
expect "POST .../books as lena (a librarian)" 403; has 'locked for create for every caller'

step "6. a single token instead of the five headers (read-only; minted by its owner, so the audience's own REST call)"
as mia member
req POST "$SYS/access/token" "${FIVE[@]}" -d '{"name": "mia-app", "description": "Mia, library app", "roles": "member", "key_type": "-r--", "token_type": "user", "expires_in_days": 7}'
expect "POST .../access/token (mia, read-only)" 201
state_put mia_token "$(jget access_token)"
coverage "an audience's token" "REST (semantic)" "POST /system/api/v1/access/token" "create_access_token mints for the CALLER; the builder cannot mint mia's token"
req GET "$AUTO/books?ps=3&pg=0&oy=id.as&fc=id" -H "LB-Access-Token: $(state_get mia_token)"
expect "GET .../books with the token only" 200; same "the token's rows" "$(printf '%s' "$BODY" | python3 -c 'import json,sys; print(" ".join(str(r["id"]) for r in json.load(sys.stdin)))')" "1 2 3"
req POST "$AUTO/books" -H "LB-Access-Token: $(state_get mia_token)" -H "Content-Type: application/json" -d '[{"id": null, "title": "x", "author": "y", "isbn": "1"}]'
expect "POST .../books with the read-only token" 401; has "key_type"

finish
