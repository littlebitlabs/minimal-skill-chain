#!/usr/bin/env bash
# Shared helpers for the step scripts. TEMPLATE: the model skill copies this to scripts/lib.sh and fills the
# names and ports from backend-plan.yaml (the FILL FROM PLAN lines). Every step starts with:  . "$(dirname "$0")/lib.sh"
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
COMPOSE_DIR=${COMPOSE_DIR:-$ROOT/minimal-setup/compose}        # where minimal-setup's setup.sh was run
STACK=${STACK:-__STACK__}                                      # compose project name: every docker compose call names it (-p)
MINIMAL_PORT=${MINIMAL_PORT:-__MINIMAL_PORT__} MCP_PORT=${MCP_PORT:-__MCP_PORT__}   # the plan's stack ports: FILL FROM PLAN, no default
M=${MINIMAL_URL:-http://127.0.0.1:$MINIMAL_PORT}       # the Minimal API
MCP=${MCP_URL:-http://127.0.0.1:$MCP_PORT/minimal/mcp/rpc/v1}
STATE=$ROOT/.state                                             # ids, passwords and tokens made by the steps (git-ignored)
ORG=__ORG__ PROJECT=__PROJECT__ SPACE=__SPACE__ DB=__DB__      # FILL FROM PLAN (backend-plan.yaml)
umask 077
mkdir -p "$STATE"

SERVER_KEY=$(sed -n 's/^ *server_key: *"\([^"]*\)".*/\1/p' "$COMPOSE_DIR/config/minimal.yml" 2>/dev/null | head -1)
[ -n "$SERVER_KEY" ] || { echo "no server key found in $COMPOSE_DIR/config/minimal.yml - run minimal-setup's setup.sh first (README)" >&2; exit 1; }

# The administrator: the five headers say who is calling.
ADMIN=(-H "X-Org-Id: $ORG" -H "X-Project-Id: $PROJECT" -H "X-Space-Id: $SPACE" -H "X-User-Id: ${ORG}-admin" -H "X-User-Roles: admin" -H "Content-Type: application/json")
# Anyone else:  as ana fan   then   "${FIVE[@]}"
as() { FIVE=(-H "X-Org-Id: $ORG" -H "X-Project-Id: $PROJECT" -H "X-Space-Id: $SPACE" -H "X-User-Id: $1" -H "X-User-Roles: $2" -H "Content-Type: application/json"); }

# ---- the transcript ----------------------------------------------------------------------------------------------
# Every request and psql call is written to $TRANSCRIPT as a copy-pasteable command with its answer, secrets masked.
# scripts/run-all.sh sets TRANSCRIPT=docs/transcript.md; a single step appends to .state/transcript.md; TRANSCRIPT=off turns it off.
TRANSCRIPT=${TRANSCRIPT-$STATE/transcript.md}
[ "$TRANSCRIPT" != off ] || TRANSCRIPT=
# mask: the server key and every secret in .state/ (*_password, *_token) become names; ports become the documented ones
mask() {
  local args=(-e "s#$SERVER_KEY#\$SERVER_KEY#g") f v n
  for f in "$STATE"/*_password "$STATE"/*_token; do
    [ -f "$f" ] || continue
    v=$(cat "$f"); n=$(basename "$f" | tr '[:lower:]' '[:upper:]')
    [ -z "$v" ] || args+=(-e "s#$v#\$$n#g")
  done
  sed -E "${args[@]}" \
         -e "s#127\.0\.0\.1:$MINIMAL_PORT#127.0.0.1:3045#g" -e "s#127\.0\.0\.1:$MCP_PORT#127.0.0.1:3046#g" \
         -e "s#(LB-Access-Token: )[^ '\"]+#\1\$TOKEN#g" -e 's#("access_token": *")[^"]+#\1<token>#g'
}
q() { case $1 in *\'*) printf '"%s"' "$1" ;; *) printf "'%s'" "$1" ;; esac; }       # quote one argument for the transcript
say_in_transcript() { if [ -n "$TRANSCRIPT" ]; then printf '%s\n' "$1" | mask >> "$TRANSCRIPT"; fi; }
chapter() { echo "== $1 =="; say_in_transcript "" ; say_in_transcript "## $1"; }
step() { echo "$1"; say_in_transcript ""; say_in_transcript "### $1"; say_in_transcript ""; }
trace_cmd() { say_in_transcript '```'; say_in_transcript "\$ $1"; }
trace_answer() { say_in_transcript "# -> $1"; say_in_transcript '```'; say_in_transcript ""; }

# req METHOD URL [curl options...]   ->  CODE (the HTTP status) and BODY (the answer)
req() {
  local out cmd a
  out=$(curl -s -m 60 -w $'\n%{http_code}' -X "$1" "${@:2}") || true
  CODE=${out##*$'\n'}
  BODY=${out%$'\n'*}
  if [ -n "$TRANSCRIPT" ]; then
    cmd="curl -s -X $1"
    for a in "${@:2}"; do case $a in -[A-Za-z]|--[a-z-]*) cmd="$cmd $a" ;; *) cmd="$cmd $(q "$a")" ;; esac; done
    trace_cmd "$cmd"; trace_answer "$CODE  $(printf '%s' "$BODY" | head -c 700)"
  fi
}

FAILS=0
# expect "what should happen" STATUS   ->  one line with the answer; a different status counts as a failure
expect() {
  local short
  short=$(printf '%s' "$BODY" | tr '\n' ' ' | mask | cut -c1-"${WIDTH:-180}")
  if [ "$CODE" = "$2" ]; then printf '  ok   %s -> %s  %s\n' "$1" "$CODE" "$short"
  else printf '  FAIL %s -> %s, expected %s  %s\n' "$1" "$CODE" "$2" "$short"; FAILS=$((FAILS + 1)); fi
}
# has "text"   ->  the answer must contain it
has() {
  case $BODY in
    *"$1"*) printf '  ok   the answer has: %s\n' "$1" ;;
    *) printf '  FAIL the answer lacks: %s\n' "$1"; FAILS=$((FAILS + 1)) ;;
  esac
}
finish() { if [ "$FAILS" = 0 ]; then echo "all checks passed"; else echo "$FAILS check(s) failed"; exit 1; fi; }

# jget KEY   ->  a value from the answer (a dotted path; list positions are numbers: 0.id)
jget() {
  printf '%s' "$BODY" | python3 -c '
import json, sys
d = json.load(sys.stdin)
for k in sys.argv[1].split("."):
    d = d[int(k)] if isinstance(d, list) else d[k]
print(d)' "$1"
}

# ---- psql inside the compose stack (no password needed there) ------------------------------------------------------
PSQL=(docker compose -p "$STACK" exec -T postgres psql -v ON_ERROR_STOP=1 -q -o /dev/null)
# sql DATABASE [USER] < statements      (USER defaults to postgres)
sql() { (cd "$COMPOSE_DIR" && "${PSQL[@]}" -U "${2:-postgres}" -d "$1"); }
# sqlf DATABASE USER FILE               run a file of statements (FILE is relative to the repo); the transcript names it
sqlf() {
  trace_cmd "docker compose -p $STACK exec -T postgres psql -U $2 -d $1 -v ON_ERROR_STOP=1 < $3"; trace_answer "(no output)"
  sql "$1" "$2" < "$ROOT/$3"
}
# sqli DATABASE USER 'STATEMENTS'       run statements given inline; the transcript shows them
sqli() {
  trace_cmd "echo $(q "$3") | docker compose -p $STACK exec -T postgres psql -U $2 -d $1 -v ON_ERROR_STOP=1"; trace_answer "(no output)"
  printf '%s\n' "$3" | sql "$1" "$2"
}
# sqlq DATABASE 'SELECT ...'            a check you can read in the transcript: the answer is in $OUT
sqlq() {
  OUT=$(cd "$COMPOSE_DIR" && docker compose -p "$STACK" exec -T postgres psql -U postgres -d "$1" -Atc "$2")
  trace_cmd "docker compose -p $STACK exec -T postgres psql -U postgres -d $1 -Atc $(q "$2")"; trace_answer "$OUT"
}
# psql_try USER DATABASE 'SQL'          a statement that may fail; the answer, error included, is in $OUT
psql_try() {
  OUT=$(cd "$COMPOSE_DIR" && docker compose -p "$STACK" exec -T postgres psql -U "$1" -d "$2" -c "$3" 2>&1) || true
  trace_cmd "docker compose -p $STACK exec -T postgres psql -U $1 -d $2 -c $(q "$3")"; trace_answer "$OUT"
}
# same "what" ACTUAL EXPECTED           ok when equal
same() {
  if [ "$2" = "$3" ]; then printf '  ok   %s: %s\n' "$1" "$2"
  else printf '  FAIL %s: %s, expected %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}
# sql_value "SELECT ..." [DATABASE]     prints the result (as the postgres superuser)
sql_value() { (cd "$COMPOSE_DIR" && docker compose -p "$STACK" exec -T postgres psql -U postgres -d "${2:-postgres}" -Atc "$1"); }

state_get() { [ -f "$STATE/$1" ] && cat "$STATE/$1" || true; }
state_put() { printf '%s' "$2" > "$STATE/$1"; }
# secret NAME  ->  the stored secret, created if missing
secret() { [ -n "$(state_get "$1")" ] || state_put "$1" "$(openssl rand -hex 12)"; state_get "$1"; }
# render FILE  ->  a definition (FILE is relative to the repo) with every __NAME__ filled from .state/<name>; printed, never written down
render() {
  python3 -c '
import os, re, sys
fill = lambda m: open(os.path.join(sys.argv[2], m.group(1).lower())).read().strip()
print(re.sub(r"__([A-Z0-9_]+)__", fill, open(sys.argv[1]).read()), end="")' "$ROOT/$1" "$STATE"
}

# ---- the MCP-first rule --------------------------------------------------------------------------------------------
# coverage OPERATION CHANNEL HOW WHY   ->  one row in docs/mcp-coverage.md (the probe's deliverable)
coverage() {
  printf '| %s | %s | %s | %s |\n' "$1" "$2" "$3" "${4:-}" | mask >> "$ROOT/docs/mcp-coverage.md"
}

# ---- MCP: the builder's own door (per-project token; scripts set MCP_TOKEN_FILE to switch projects) -----------------
MCP_TOKEN_FILE=${MCP_TOKEN_FILE:-$STATE/builder_${PROJECT}_token}
mcp() { MCP_URL="$MCP" MCP_TOKEN_FILE="$MCP_TOKEN_FILE" TRANSCRIPT="${TRANSCRIPT:-off}" python3 "$ROOT/scripts/mcp.py" "$@"; }
# mcp_ok "label" TOOL 'JSON'  /  mcp_refused "label" TOOL 'JSON'   ->  the answer is in $OUT and $BODY
mcp_ok()      { OUT=$(mcp call "$2" "$3"); BODY=$OUT; case $OUT in '{"isError": false'*) echo "  ok   $1  $(printf '%s' "$OUT" | mask | cut -c1-150)" ;; *) echo "  FAIL $1  $(printf '%s' "$OUT" | mask | cut -c1-260)"; FAILS=$((FAILS + 1)) ;; esac; }
mcp_refused() { OUT=$(mcp call "$2" "$3"); BODY=$OUT; case $OUT in '{"isError": true'*) echo "  ok   $1 is refused  $(printf '%s' "$OUT" | mask | cut -c1-230)" ;; *) echo "  FAIL $1 was not refused: $(printf '%s' "$OUT" | mask | cut -c1-200)"; FAILS=$((FAILS + 1)) ;; esac; }
# jmcp KEY   ->  a value from an MCP answer's result in $OUT (dicts only)
jmcp() { printf '%s' "$OUT" | python3 -c 'import json, sys; print(json.load(sys.stdin)["result"][sys.argv[1]])' "$1"; }
