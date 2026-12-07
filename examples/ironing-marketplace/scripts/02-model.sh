#!/usr/bin/env bash
# Chain step 2 - Model: one database of your own, an organization, a project that registers the database
# (created while it is still empty), a space, the schema and sample rows in plain SQL, then tell Minimal about
# exactly what is served. MCP-first from the moment a token can exist.
. "$(dirname "$0")/lib.sh"
chapter "Chapter 2 - Model"
SYS="$M/minimal/system/api/v1"
AUTO="$M/minimal/api/rest/auto/v1/iron/mkt/pg/$DB"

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
OW=$(secret iron_owner_password); AP=$(secret iron_api_password); LP=$(secret iron_app_password)
if [ -z "$(sql_value "SELECT 1 FROM pg_roles WHERE rolname = 'iron_owner'")" ]; then
  sqli postgres postgres "CREATE ROLE iron_owner LOGIN PASSWORD '$OW'; CREATE ROLE iron_api LOGIN PASSWORD '$AP'; CREATE ROLE iron_app LOGIN PASSWORD '$LP';"
else
  sqli postgres postgres "ALTER ROLE iron_owner PASSWORD '$OW'; ALTER ROLE iron_api PASSWORD '$AP'; ALTER ROLE iron_app PASSWORD '$LP';"
fi
[ -n "$(sql_value "SELECT 1 FROM pg_database WHERE datname = '$DB'")" ] || sqli postgres postgres "CREATE DATABASE $DB OWNER iron_owner;"
echo "  ok   database $DB, logins iron_owner, iron_api, iron_app"

if [ -n "$(state_get bootstrap_done)" ]; then
  step "2-4. org, project, space, MCP, builder token: already created in this run (re-run); kept"
  echo "  ok   bootstrap kept ($(state_get bootstrap_done))"
else

step "2. the organization (needs the server key: there is no MCP tool for it)"
req POST "$SYS/org" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:ironing-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json" -d '{
  "org_id": "ironing", "name": "Ironing Marketplace", "abbreviation": "iron",
  "admin_email": "ops@example.test", "admin_name": "Ops", "address": "-", "state": "-", "country": "IN", "pin_code": "000000",
  "org_read_roles": "admin", "org_write_roles": "admin", "org_delete_roles": "admin", "project_create_roles": "admin"}'
expect "POST /minimal/system/api/v1/org" 201
coverage "create the organization" "REST (server key)" "POST /system/api/v1/org" "no org tool; the server key cannot ride MCP"

step "3. the project registers the database with iron_api, while the database is still empty; then the space"
req POST "$SYS/project" "${ADMIN[@]}" -d "{
  \"org_id\": \"ironing\", \"project_id\": \"marketplace\", \"name\": \"Marketplace\", \"abbreviation\": \"mkt\",
  \"description\": \"Ironing marketplace\",
  \"database\": [{\"host_details\": [{\"host\": \"postgres\", \"port\": \"5432\"}], \"username\": \"iron_api\", \"password\": \"$AP\",
                 \"db_name\": \"$DB\", \"db_type\": \"postgres\", \"ssl_mode\": \"disable\"}],
  \"project_read_roles\": \"admin,builder\", \"project_write_roles\": \"admin,builder\", \"project_delete_roles\": \"admin\"}"
expect "POST /minimal/system/api/v1/project (marketplace)" 201
coverage "create the first project" "REST (bootstrap)" "POST /system/api/v1/project" "an MCP token is project-bound: no project, no token, no MCP"
req POST "$SYS/space" "${ADMIN[@]}" -d '[{"space_id": "dev", "org_id": "ironing", "project_id": "marketplace", "name": "Dev", "description": "Where definitions are written and tried", "email": "ops@example.test"}]'
expect "POST /minimal/system/api/v1/space" 201
coverage "create the first space" "REST (bootstrap)" "POST /system/api/v1/space" "same bootstrap: the token names a space"

step "4. MCP on for the space (server key), the builder's token, a session, and the tool list"
req PATCH "$SYS/space/mcp" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:ironing-admin" -H "X-User-Roles: admin" -H "X-Org-Id: $ORG" -H "X-Project-Id: $PROJECT" -H "X-Space-Id: $SPACE" -H "Content-Type: application/json" -d '{"space_id": "dev", "org_id": "ironing", "project_id": "marketplace", "enabled": true}'
expect "PATCH /minimal/system/api/v1/space/mcp (marketplace)" 200
coverage "enable MCP on a space" "REST (server key)" "PATCH /system/api/v1/space/mcp" "server-key operation"
req POST "$SYS/access/token" -H "X-Org-Id: $ORG" -H "X-Project-Id: $PROJECT" -H "X-Space-Id: $SPACE" -H "X-User-Id: iron-builder" -H "X-User-Roles: builder" -H "Content-Type: application/json" -d '{"name": "iron-builder", "description": "The chain builder, marketplace project", "roles": "builder", "key_type": "crud", "token_type": "mcp", "expires_in_days": 7}'
expect "POST /minimal/system/api/v1/access/token (builder, marketplace)" 201
state_put builder_marketplace_token "$(jget access_token)"; rm -f "$STATE/builder_marketplace_token.session"
coverage "the builder's first token" "REST (bootstrap)" "POST /system/api/v1/access/token" "the door MCP rides through cannot mint itself"
OUT=$(mcp start-session "Chain builder" "Building the ironing marketplace (model step)"); BODY=$OUT
case $OUT in *session_id*) echo "  ok   start_ai_session (builder, marketplace)" ;; *) echo "  FAIL start_ai_session  $(printf '%s' "$OUT" | cut -c1-200)"; FAILS=$((FAILS + 1)) ;; esac
python3 - "$STATE" "$MCP" <<'EOF'
import json, os, sys, urllib.request
state = sys.argv[1]
tok = open(os.path.join(state, "builder_marketplace_token")).read().strip()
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
if [ -z "$(sql_value "SELECT 1 FROM information_schema.tables WHERE table_name = 'orders'" "$DB")" ]; then
  sqlf "$DB" iron_owner db/schema.sql
  sqlf "$DB" iron_owner db/seed.sql
  sqlf "$DB" iron_owner db/roles.sql
  coverage "schema, seed, grants" "psql (by design)" "db/schema.sql, db/seed.sql, db/roles.sql" "the database stays yours; the chain keeps SQL in SQL"
else
  echo "  ok   schema already in place (re-run); kept"
fi
sqlq "$DB" "SELECT (SELECT count(*) FROM customers) || ' customers, ' || (SELECT count(*) FROM providers) || ' providers, ' || (SELECT count(*) FROM orders) || ' orders, ' || (SELECT count(*) FROM payments) || ' payments'"
same "the seed" "$OUT" "4 customers, 3 providers, 7 orders, 1 payments"

step "6. tell Minimal about exactly what is served: three tables, indexed one by one over MCP"
for t in settings customers providers; do
  mcp_ok "index_project_table ($t)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"$t\"}"
done
coverage "index the served tables" "MCP" "index_project_table" ""

step "7. the first table serves"
read_settings() {
  req GET "$AUTO/settings?ps=1&pg=0${1-}" "${ADMIN[@]}"
  # right after an ALTER + re-index one pooled connection can answer a transient 417: retry once
  if [ "$CODE" = 417 ] && printf '%s' "$BODY" | grep -q 'cached plan'; then req GET "$AUTO/settings?ps=1&pg=0${1-}" "${ADMIN[@]}"; fi
}
read_settings
expect "GET .../settings?ps=1&pg=0 (the settings serve)" 200; has '"timezone":"UTC"'

step "8. what is not opened is not served: orders, payments and reminders answer 403, fully locked"
for t in orders payments reminders; do
  req GET "$AUTO/$t?ps=1&pg=0" "${ADMIN[@]}"; expect "GET .../$t (auto-catalogued, fully locked)" 403; has 'locked for read for every caller'
done
req GET "$AUTO/no_such_table?ps=1&pg=0" "${ADMIN[@]}"
expect "GET .../no_such_table (not a real table)" 412; has 'no table, view, or materialized view'
req GET "$SYS/project/table/permission/all?ps=50&pg=0" "${ADMIN[@]}"
MASKS=$(printf '%s' "$BODY" | python3 -c '
import json, sys
rows = json.load(sys.stdin)
bad = [r["table_name"] for r in rows if r["table_name"] in ("orders","payments","reminders") and r["lock_mask"] != 4095]
print("hidden tables mask 4095" if not bad else "UNLOCKED: " + ",".join(bad))')
same "the hidden tables stay fully locked" "$MASKS" "hidden tables mask 4095"

step "9. change the schema later: a new column answers 417 until that one table is re-indexed"
sqli "$DB" iron_owner "ALTER TABLE settings ADD COLUMN IF NOT EXISTS note text"
read_settings "&fc=id,note"
expect "GET .../settings?fc=id,note before the re-index" 417; has 'unknown column'
mcp_ok "index_project_table (settings, again)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"settings\"}"
read_settings "&fc=id,note"
expect "GET .../settings?fc=id,note after the re-index" 200
sqli "$DB" iron_owner "ALTER TABLE settings DROP COLUMN note"
mcp_ok "index_project_table (settings, column gone)" index_project_table "{\"db_type\": \"postgres\", \"schema\": \"$DB\", \"table\": \"settings\"}"
read_settings
expect "GET .../settings after dropping the column and re-indexing" 200
coverage "re-index after ALTER" "MCP" "index_project_table" ""

finish
