#!/usr/bin/env bash
# Chain step 2 - Model: one database of your own, three logins, an organization, a project that registers the
# database (created while the database is still empty, so nothing is catalogued by accident), a space, the
# schema and sample rows in plain SQL, then tell Minimal about exactly what is served. MCP-first from the
# moment a token can exist; everything before that is the recorded REST bootstrap.
. "$(dirname "$0")/lib.sh"
chapter "Chapter 2 - Model"
SYS="$M/minimal/system/api/v1"
AUTO="$M/minimal/api/rest/auto/v1/lib/lend/pg/$DB"

step "0. this run's start, and a fresh coverage table (the MCP-first record)"
[ -n "$(state_get bootstrap_done)" ] || state_put run_started "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
[ -n "$(state_get bootstrap_done)" ] || cat > "$ROOT/docs/mcp-coverage.md" <<'EOT'
# MCP coverage: every builder operation, and the channel it ran on

The chain is MCP-first on purpose: it doubles as a probe of whether a backend can be built on Minimal
without REST. Every operation below names the channel that actually ran in this build (Minimal 0.69.2;
the full tool list with schemas: `.state/mcp_tools.json`, saved by the model step). "REST (bootstrap)"
means no credential channel existed yet; "REST (semantic)" means a tool exists but cannot carry the
operation's meaning; "REST (refused)" means the tool exists and refused the call, with the real answer
quoted; "REST (server key)" is an operation Minimal reserves for the server key.

| Operation | Channel | Tool / endpoint | Why not MCP (when REST) |
|---|---|---|---|
EOT
echo "  ok   run_started written; docs/mcp-coverage.md reset"

step "1. one database of your own, and three logins: the owner, the API's (reads only what is served), the app's definitions"
OW=$(secret lib_owner_password); AP=$(secret lib_api_password); LP=$(secret lib_app_password)
if [ -z "$(sql_value "SELECT 1 FROM pg_roles WHERE rolname = 'lib_owner'")" ]; then
  sqli postgres postgres "CREATE ROLE lib_owner LOGIN PASSWORD '$OW'; CREATE ROLE lib_api LOGIN PASSWORD '$AP'; CREATE ROLE lib_app LOGIN PASSWORD '$LP';"
else
  sqli postgres postgres "ALTER ROLE lib_owner PASSWORD '$OW'; ALTER ROLE lib_api PASSWORD '$AP'; ALTER ROLE lib_app PASSWORD '$LP';"
fi
[ -n "$(sql_value "SELECT 1 FROM pg_database WHERE datname = '$DB'")" ] || sqli postgres postgres "CREATE DATABASE $DB OWNER lib_owner;"
echo "  ok   database $DB, logins lib_owner, lib_api, lib_app"

if [ -n "$(state_get bootstrap_done)" ]; then
  step "2-4. org, project, space, MCP, builder token: already created in this run (re-run); kept"
  echo "  ok   bootstrap kept ($(state_get bootstrap_done))"
else

step "2. the organization (needs the server key: there is no MCP tool for it)"
req POST "$SYS/org" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:library-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json" -d '{
  "org_id": "library", "name": "Library Lending", "abbreviation": "lib",
  "admin_email": "ops@example.test", "admin_name": "Ops", "address": "-", "state": "-", "country": "IN", "pin_code": "000000",
  "org_read_roles": "admin", "org_write_roles": "admin", "org_delete_roles": "admin", "project_create_roles": "admin"}'
expect "POST /minimal/system/api/v1/org" 201
coverage "create the organization" "REST (server key)" "POST /system/api/v1/org" "no org tool; the server key cannot ride MCP"

step "3. the project registers the database with lib_api, while the database is still empty; then the space"
req POST "$SYS/project" "${ADMIN[@]}" -d "{
  \"org_id\": \"library\", \"project_id\": \"lending\", \"name\": \"Lending\", \"abbreviation\": \"lend\",
  \"description\": \"Library lending\",
  \"database\": [{\"host_details\": [{\"host\": \"postgres\", \"port\": \"5432\"}], \"username\": \"lib_api\", \"password\": \"$AP\",
                 \"db_name\": \"$DB\", \"db_type\": \"postgres\", \"ssl_mode\": \"disable\"}],
  \"project_read_roles\": \"admin,builder\", \"project_write_roles\": \"admin,builder\", \"project_delete_roles\": \"admin\"}"
expect "POST /minimal/system/api/v1/project (lending)" 201
coverage "create the first project" "REST (bootstrap)" "POST /system/api/v1/project" "an MCP token is project-bound: no project, no token, no MCP"
req POST "$SYS/space" "${ADMIN[@]}" -d '[{"space_id": "dev", "org_id": "library", "project_id": "lending", "name": "Dev", "description": "Where definitions are written and tried", "email": "ops@example.test"}]'
expect "POST /minimal/system/api/v1/space" 201
coverage "create the first space" "REST (bootstrap)" "POST /system/api/v1/space" "same bootstrap: the token names a space"

step "4. MCP on for the space (server key), the builder's token, a session, and the tool list"
req PATCH "$SYS/space/mcp" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:library-admin" -H "X-User-Roles: admin" -H "X-Org-Id: $ORG" -H "X-Project-Id: $PROJECT" -H "X-Space-Id: $SPACE" -H "Content-Type: application/json" -d '{"space_id": "dev", "org_id": "library", "project_id": "lending", "enabled": true}'
expect "PATCH /minimal/system/api/v1/space/mcp (lending)" 200
coverage "enable MCP on a space" "REST (server key)" "PATCH /system/api/v1/space/mcp" "server-key operation"
req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $PROJECT" -H "X-Space-Id: $SPACE" -H "X-User-Id: mcp:lib-builder" -H "X-User-Roles: builder" -H "Content-Type: application/json" -d '{"name": "lib-builder", "description": "The chain builder, lending project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
expect "POST /minimal/system/api/v1/access/token (builder, lending)" 201
state_put builder_lending_token "$(jget access_token)"; rm -f "$STATE/builder_lending_token.session"
coverage "the builder's first token" "REST (bootstrap)" "POST /system/api/v1/access/token" "the door MCP rides through cannot mint itself"
OUT=$(mcp start-session "Chain builder" "Building the library-lending backend (model step)"); BODY=$OUT
case $OUT in *session_id*) echo "  ok   start_ai_session (builder, lending)" ;; *) echo "  FAIL start_ai_session  $(printf '%s' "$OUT" | cut -c1-200)"; FAILS=$((FAILS + 1)) ;; esac
python3 - "$STATE" "$MCP" <<'EOF'
import json, os, sys, urllib.request
state = sys.argv[1]
tok = open(os.path.join(state, "builder_lending_token")).read().strip()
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
trace_cmd "curl -s -X POST \$MCP_URL -H 'LB-Access-Token: \$TOKEN' -d '{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}'"; trace_answer "the tool list (names and schemas in .state/mcp_tools.json)"
coverage "enumerate the tools" "MCP" "tools/list" ""
state_put bootstrap_done "$(date -u +%Y-%m-%dT%H:%M:%SZ)"

fi  # bootstrap

step "5. the schema, the sample rows and the grants, in plain SQL, as the owner"
if [ -z "$(sql_value "SELECT 1 FROM information_schema.tables WHERE table_name = 'books'" "$DB")" ]; then
  sqlf "$DB" lib_owner db/schema.sql
  sqlf "$DB" lib_owner db/seed.sql
  sqlf "$DB" lib_owner db/roles.sql
  coverage "schema, seed, grants" "psql (by design)" "db/schema.sql, db/seed.sql, db/roles.sql" "the database stays yours; a ddl_* tool family exists but the chain keeps SQL in SQL"
else
  echo "  ok   schema already in place (re-run); kept"
fi
sqlq "$DB" "SELECT (SELECT count(*) FROM books) || ' books, ' || (SELECT count(*) FROM copies) || ' copies, ' || (SELECT count(*) FROM loans) || ' loans, ' || (SELECT count(*) FROM reminders) || ' reminders'"
same "the seed" "$OUT" "3 books, 5 copies, 3 loans, 0 reminders"

step "6. tell Minimal about exactly what is served: index books, per object, over MCP (never the project-level index: hidden stays unknown)"
mcp_ok "index_project_table (books)" index_project_table '{"db_type": "postgres", "schema": "library", "table": "books"}'
coverage "index a served object" "MCP" "index_project_table" ""

step "7. the first table serves"
req GET "$AUTO/books?ps=1&pg=0&oy=id.as" "${ADMIN[@]}"
# GOTCHA on 0.69.2: right after an ALTER + re-index, a pooled connection can answer one transient
# 417 "cached plan must not change result type (SQLSTATE 0A000)"; the next request is clean.
if [ "$CODE" = 417 ] && printf '%s' "$BODY" | grep -q 'cached plan'; then
  echo "  note transient 417 'cached plan must not change result type' (stale pooled plan after ALTER); retrying once"
  req GET "$AUTO/books?ps=1&pg=0&oy=id.as" "${ADMIN[@]}"
fi
expect "GET .../books?ps=1&pg=0 (the catalogue serves)" 200; has '"title":"The Left Hand of Darkness"'

step "8. what is not opened is not served: the people, copy, loan and reminder tables answer 403, fully locked"
# DIVERGENCE from 0.62.13: Core 0.69.2 watches the registered database and auto-catalogues every table as
# the DDL creates it, FULLY LOCKED (lock_mask 4095, read included). A hidden table therefore answers
# 403 "locked for read for every caller" instead of the old 412 "not in the catalog"; only a name that does
# not exist in the database still answers 412. Locked-by-default is the stronger default; the go-live sweep
# must now check the mask of every auto-catalogued table instead of relying on "never indexed = never served".
for t in members librarians branches copies loans reminders; do
  req GET "$AUTO/$t?ps=1&pg=0" "${ADMIN[@]}"; expect "GET .../$t (auto-catalogued, fully locked)" 403; has 'locked for read for every caller'
done
req GET "$AUTO/no_such_table?ps=1&pg=0" "${ADMIN[@]}"
expect "GET .../no_such_table (not a real table)" 412; has 'no table, view, or materialized view'
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${ADMIN[@]}"
HIDDEN_MASKS=$(printf '%s' "$BODY" | python3 -c '
import json, sys
rows = json.load(sys.stdin)
bad = [r["table_name"] for r in rows if r["table_name"] != "books" and r["lock_mask"] != 4095]
print("all hidden tables mask 4095" if not bad else "UNLOCKED: " + ",".join(bad))')
same "auto-catalogued tables stay fully locked" "$HIDDEN_MASKS" "all hidden tables mask 4095"

step "9. change the schema later: add a column, the old shape answers 417 until that one table is re-indexed"
if [ -n "$(sql_value "SELECT 1 FROM information_schema.columns WHERE table_name = 'books' AND column_name = 'subtitle'" "$DB")" ]; then
  sqli "$DB" lib_owner "ALTER TABLE books DROP COLUMN subtitle"   # a re-run starts from the shape without it
  mcp call index_project_table '{"db_type": "postgres", "schema": "library", "table": "books"}' > /dev/null
fi
sqli "$DB" lib_owner "ALTER TABLE books ADD COLUMN IF NOT EXISTS subtitle text"
req GET "$AUTO/books?ps=1&pg=0&fc=id,subtitle" "${ADMIN[@]}"
expect "GET .../books?fc=id,subtitle before the re-index" 417; has 'unknown column'
mcp_ok "index_project_table (books, again)" index_project_table '{"db_type": "postgres", "schema": "library", "table": "books"}'
req GET "$AUTO/books?ps=1&pg=0&fc=id,subtitle&oy=id.as" "${ADMIN[@]}"
expect "GET .../books?fc=id,subtitle after the re-index" 200
coverage "re-index after ALTER" "MCP" "index_project_table" ""

finish
