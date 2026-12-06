#!/usr/bin/env bash
# Start over: deletes the org "library" (and everything under it in Minimal: both projects), the database
# "library", its logins and the local state (except the owner's password). It never touches anything else in
# your Minimal. Run it as:  scripts/99-reset.sh --yes
TRANSCRIPT=off
. "$(dirname "$0")/lib.sh"
[ "${1-}" = "--yes" ] || { echo "This deletes the org $ORG, the database $DB and $STATE. Run again with --yes."; exit 1; }

req DELETE "$M/minimal/system/api/v1/org" -H "X-Server-Key: $SERVER_KEY" -H "X-User-Id: sys:library-admin" -H "X-User-Roles: admin" -H "X-Org-Id: $ORG" -H "Content-Type: application/json"
echo "DELETE /minimal/system/api/v1/org -> $CODE $(printf '%s' "$BODY" | cut -c1-120)"
echo "DROP DATABASE IF EXISTS $DB WITH (FORCE); DROP ROLE IF EXISTS lib_owner; DROP ROLE IF EXISTS lib_api; DROP ROLE IF EXISTS lib_app; DROP ROLE IF EXISTS lib_agent_read; DROP ROLE IF EXISTS lib_agent_act;" | sql postgres
# Minimal keeps some settings (row scopes, connections) in memory: restart it so a new org of the same name starts clean
(cd "$COMPOSE_DIR" && docker compose -p "$STACK" restart minimal >/dev/null 2>&1)
for _ in $(seq 1 30); do curl -sf -m 2 "$M/minimal/proof/v1/ping" >/dev/null && break; sleep 2; done
# keep the owner's password: Minimal may still hold it in memory for this project id
find "$STATE" -mindepth 1 ! -name lib_owner_password -delete
echo "reset done"
