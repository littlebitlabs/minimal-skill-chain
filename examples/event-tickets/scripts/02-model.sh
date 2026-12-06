#!/usr/bin/env bash
# Chain step 2 - Model: one database of your own, three logins, an organization, a project that registers the
# database (created while the database is still empty, so nothing is catalogued by accident), a space, the
# schema and sample rows in plain SQL, then tell Minimal about exactly what is served. MCP-first from the
# moment a token can exist; everything before that is the recorded REST bootstrap.
. "$(dirname "$0")/lib.sh"
chapter "Chapter 2 - Model"
SYS="$M/minimal/system/api/v1"
AUTO="$M/minimal/api/rest/auto/v1/tix/box/pg/$DB"

step "0. this run's start, and a fresh coverage table (the MCP-first record)"
state_put run_started "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
cat > "$ROOT/docs/mcp-coverage.md" <<'EOT'
# MCP coverage: every builder operation, and the channel it ran on

The chain is MCP-first on purpose: it doubles as a probe of whether a backend can be built on Minimal
without REST. Every operation below names the channel that actually ran in this build (Minimal 0.62.13,
115 tools on the MCP listener; the full tool list with schemas: `.state/mcp_tools.json`, saved by the model
step). "REST (bootstrap)" means no credential channel existed yet; "REST (semantic)" means a tool exists but
cannot carry the operation's meaning; "REST (refused)" means the tool exists and refused the call, with the
real answer quoted; "REST (server key)" is an operation Minimal reserves for the server key.

| Operation | Channel | Tool / endpoint | Why not MCP (when REST) |
|---|---|---|---|
EOT
echo "  ok   run_started written; docs/mcp-coverage.md reset"

step "1. one database of your own, and three logins: the owner, the API's (reads only what is served), the app's definitions"
OW=$(secret tix_owner_password); AP=$(secret box_api_password); LP=$(secret box_app_password)
if [ -z "$(sql_value "SELECT 1 FROM pg_roles WHERE rolname = 'tix_owner'")" ]; then
  sqli postgres postgres "CREATE ROLE tix_owner LOGIN PASSWORD '$OW'; CREATE ROLE box_api LOGIN PASSWORD '$AP'; CREATE ROLE box_app LOGIN PASSWORD '$LP';"
else
  sqli postgres postgres "ALTER ROLE tix_owner PASSWORD '$OW'; ALTER ROLE box_api PASSWORD '$AP'; ALTER ROLE box_app PASSWORD '$LP';"
fi
[ -n "$(sql_value "SELECT 1 FROM pg_database WHERE datname = '$DB'")" ] || sqli postgres postgres "CREATE DATABASE $DB OWNER tix_owner;"
echo "  ok   database $DB, logins tix_owner, box_api, box_app"

step "2. the organization (needs the server key: there is no MCP tool for it)"
req POST "$SYS/org" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:tix-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json" -d '{
  "org_id": "tix", "name": "Tickets", "abbreviation": "tix",
  "admin_email": "ops@example.test", "admin_name": "Ops", "address": "-", "state": "-", "country": "IN", "pin_code": "000000",
  "org_read_roles": "admin", "org_write_roles": "admin", "org_delete_roles": "admin", "project_create_roles": "admin"}'
expect "POST /minimal/system/api/v1/org" 201
coverage "create the organization" "REST (server key)" "POST /system/api/v1/org" "no org tool; the server key cannot ride MCP"

step "3. the project registers the database with box_api, while the database is still empty; then the space"
req POST "$SYS/project" "${ADMIN[@]}" -d "{
  \"org_id\": \"tix\", \"project_id\": \"box\", \"name\": \"Box Office\", \"abbreviation\": \"box\",
  \"description\": \"Event tickets\",
  \"database\": [{\"host_details\": [{\"host\": \"postgres\", \"port\": \"5432\"}], \"username\": \"box_api\", \"password\": \"$AP\",
                 \"db_name\": \"$DB\", \"db_type\": \"postgres\", \"ssl_mode\": \"disable\"}],
  \"project_read_roles\": \"admin,builder\", \"project_write_roles\": \"admin,builder\", \"project_delete_roles\": \"admin\"}"
expect "POST /minimal/system/api/v1/project (box)" 201
coverage "create the first project" "REST (bootstrap)" "POST /system/api/v1/project" "an MCP token is project-bound: no project, no token, no MCP"
req POST "$SYS/space" "${ADMIN[@]}" -d '[{"space_id": "dev", "org_id": "tix", "project_id": "box", "name": "Dev", "description": "Where definitions are written and tried", "email": "ops@example.test"}]'
expect "POST /minimal/system/api/v1/space" 201
coverage "create the first space" "REST (bootstrap)" "POST /system/api/v1/space" "same bootstrap: the token names a space"

step "4. MCP on for the space (server key), the builder's token, a session, and the tool list"
req PATCH "$SYS/space/mcp" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:tix-admin" -H "X-User-Roles: admin" -H "X-Org-Id: $ORG" -H "X-Project-Id: $PROJECT" -H "X-Space-Id: $SPACE" -H "Content-Type: application/json" -d '{"space_id": "dev", "org_id": "tix", "project_id": "box", "enabled": true}'
expect "PATCH /minimal/system/api/v1/space/mcp (box)" 200
coverage "enable MCP on a space" "REST (server key)" "PATCH /system/api/v1/space/mcp" "server-key operation"
req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $PROJECT" -H "X-Space-Id: $SPACE" -H "X-User-Id: mcp:tix-builder" -H "X-User-Roles: builder" -H "Content-Type: application/json" -d '{"name": "tix-builder", "description": "The chain builder, box project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
expect "POST /minimal/system/api/v1/access/token (builder, box)" 201
state_put builder_box_token "$(jget access_token)"; rm -f "$STATE/builder_box_token.session"
coverage "the builder's first token" "REST (bootstrap)" "POST /system/api/v1/access/token" "the door MCP rides through cannot mint itself"
OUT=$(mcp start-session "Chain builder" "Building the event-tickets backend (model step)"); BODY=$OUT
case $OUT in *session_id*) echo "  ok   start_ai_session (builder, box)" ;; *) echo "  FAIL start_ai_session  $(printf '%s' "$OUT" | cut -c1-200)"; FAILS=$((FAILS + 1)) ;; esac
python3 - "$STATE" "$MCP" <<'EOF'
import json, os, sys, urllib.request
state = sys.argv[1]
tok = open(os.path.join(state, "builder_box_token")).read().strip()
body = {"jsonrpc": "2.0", "id": 1, "method": "tools/list"}
req = urllib.request.Request(sys.argv[2],
    json.dumps(body).encode(), {"Content-Type": "application/json", "Accept": "application/json, text/event-stream", "LB-Access-Token": tok})
raw = urllib.request.urlopen(req, timeout=60).read().decode()
for line in raw.splitlines():
    if line.startswith("data:"):
        raw = line[5:].strip()
        break
tools = json.loads(raw)["result"]["tools"]
open(os.path.join(state, "mcp_tools.json"), "w").write(json.dumps(tools, indent=1))
print("  ok   tools/list: %d tools -> .state/mcp_tools.json" % len(tools))
EOF
trace_cmd "curl -s -X POST \$MCP_URL -H 'LB-Access-Token: \$TOKEN' -d '{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}'"; trace_answer "115 tools (names and schemas in .state/mcp_tools.json)"
coverage "enumerate the tools" "MCP" "tools/list" ""

step "5. the schema, the sample rows and the grants, in plain SQL, as the owner"
sqlf "$DB" tix_owner db/schema.sql
sqlf "$DB" tix_owner db/seed.sql
sqlf "$DB" tix_owner db/roles.sql
coverage "schema, seed, grants" "psql (by design)" "db/schema.sql, db/seed.sql, db/roles.sql" "the database stays yours; a ddl_* tool family exists but the chain keeps SQL in SQL"
sqlq "$DB" "SELECT (SELECT count(*) FROM events) || ' events, ' || (SELECT count(*) FROM seats) || ' seats, ' || (SELECT count(*) FROM orders) || ' orders, ' || (SELECT count(*) FROM payments) || ' payments'"
same "the seed" "$OUT" "3 events, 9 seats, 3 orders, 4 payments"

step "6. tell Minimal about exactly what is served: index events, per object, over MCP (never the project-level index: hidden stays unknown)"
mcp_ok "index_project_table (events)" index_project_table '{"db_type": "postgres", "schema": "tickets", "table": "events"}'
coverage "index a served object" "MCP" "index_project_table" ""

step "7. the first table serves"
req GET "$AUTO/events?ps=1&pg=0&oy=id.as" "${ADMIN[@]}"
expect "GET .../events?ps=1&pg=0 (the catalogue serves)" 200; has '"name":"Riverside Concert"'

step "8. what is not indexed is not served: the people and order tables, and internal_notes, answer 412"
for t in internal_notes orders payments fans; do
  req GET "$AUTO/$t?ps=1&pg=0" "${ADMIN[@]}"; expect "GET .../$t (not served)" 412
done

step "9. change the schema later: add a column, the old shape answers 417 until that one table is re-indexed"
sqli "$DB" tix_owner "ALTER TABLE events ADD COLUMN IF NOT EXISTS tagline text"
req GET "$AUTO/events?ps=1&pg=0&fc=id,tagline" "${ADMIN[@]}"
expect "GET .../events?fc=id,tagline before the re-index" 417; has 'unknown column'
mcp_ok "index_project_table (events, again)" index_project_table '{"db_type": "postgres", "schema": "tickets", "table": "events"}'
req GET "$AUTO/events?ps=1&pg=0&fc=id,tagline&oy=id.as" "${ADMIN[@]}"
expect "GET .../events?fc=id,tagline after the re-index" 200
coverage "re-index after ALTER" "MCP" "index_project_table" ""

finish
