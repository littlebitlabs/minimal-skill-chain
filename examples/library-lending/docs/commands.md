# Command record: every command, in the order it was run

Library-lending backend built by the skill chain, 2026-12-06, as the chain's first run on the LATEST Minimal
release (Core 0.69.2, minimal-setup 0.3.0, Relay 0.2.4) - the per-upgrade regression against the 0.62.13
baseline in `examples/event-tickets/`. Everything below ran for real on a Mac (Apple Silicon, Docker Compose
v2). Output is trimmed (`... (trimmed)`); secrets are never shown (the server key, passwords and tokens are
masked or read from files; the names and paths of unrelated stacks in the look-around are masked too).
Part 1 is the look around and the setup of Minimal; part 2 is the MCP probe
(which builder operations have a tool on 0.69.2, and what changed); the step scripts' own commands and
answers are in [transcript.md](transcript.md); the MCP coverage table is [mcp-coverage.md](mcp-coverage.md);
the divergences vs 0.62.13 are in [latest-minimal-notes.md](latest-minimal-notes.md).

## Part 1. Look before you start, then set up Minimal on its own name and ports

Other Minimal stacks live on this machine (two running, one of them on the standard ports), so look first:
which compose projects exist, which containers run, which ports are taken. Their names and paths are not
this repo's to publish, so they are masked below (`other-N`, `<masked>`); statuses and ports are real.

```
$ docker compose ls -a
NAME                STATUS              CONFIG FILES
other-1             exited(14)          <masked>/docker-compose.yaml,...
other-2             exited(3)           <masked>/docker-compose.yml
other-3             exited(3)           <masked>/minimal-setup/compose/docker-compose.yml
other-4             running(3)          <masked>/minimal-setup/compose/docker-compose.yml
other-5             exited(15)          <masked>/docker-compose.yml
other-6             running(3)          <masked>/docker-compose.yml
```

```
$ docker ps --format '{{.Names}} | {{.Ports}} | {{.Status}}'
other-4-minimal-1 | 127.0.0.1:3045-3046->3045-3046/tcp | Up 12 hours (healthy)
other-4-postgres-1 | 5432/tcp | Up 12 hours (healthy)
other-4-relay-1 |  | Up 12 hours (healthy)
other-6-minimal-1 | 127.0.0.1:23045->3045/tcp, 127.0.0.1:23046->3046/tcp | Up 18 hours (healthy)
other-6-postgres-1 | 5432/tcp | Up 24 hours (healthy)
other-6-relay-1 |  | Up 24 hours (healthy)
```

```
$ lsof -nP -iTCP -sTCP:LISTEN | grep -E ':150[0-9]{2} ' || echo 'nothing listens on 15000-15099'
nothing listens on 15000-15099
```

Clone the public setup repository into this folder (git-ignored). The head is release 0.3.0 - its title
already names one divergence this run must prove.

```
$ git clone https://github.com/littlebitlabs/minimal-setup.git
Cloning into 'minimal-setup'...
$ cd minimal-setup && git log -1 --format='%h %ad %s' --date=short
f31ac97 2026-12-03 Release 0.3.0: Minimal 0.69.2, Relay 0.2.4, MCP user ids need no prefix
```

Run setup on this repo's own ports (15045 for the API, 15046 for MCP), with the two licence files from where
the owner keeps them (staged into the git-ignored `.state/`, never shown). Everything it writes (`.env`,
`config/`, `license/`) is git-ignored.

```
$ cd compose && MINIMAL_PORT=15045 MCP_PORT=15046 ./setup.sh <slug> /path/to/license.json /path/to/license-secret.json
setup done. Next:
  ./fetch-binaries.sh
  docker compose up -d --build        (prefix with sudo if your user is not in the docker group)
Server key for the client UI:  grep -m1 server_key config/minimal.yml
MCP server (on by default): http://127.0.0.1:15046/minimal/mcp/rpc/v1   health: .../minimal/mcp/ops/v1/health   needs an access token, see guides/mcp.md
```

The compose file starts with `name: minimal-setup`, so a clone without its own name is the SAME compose
project as every other clone on this machine. Give the stack its own name; every later command also passes
`-p mskc-core`.

```
$ echo COMPOSE_PROJECT_NAME=mskc-core >> .env && docker compose config | grep '^name:'
name: mskc-core
```

Fetch the binaries (each one is checked against a pinned SHA-256).

```
$ ./fetch-binaries.sh
minimal 0.69.2: installed in minimal/bin/linux-arm64
relay 0.2.4: installed in relay/bin/linux-arm64
minimal-schema 0.69.2: installed in schema/
```

Start the stack (first run builds three images; always with -p).

```
$ docker compose -p mskc-core up -d --build
 ... (trimmed)
 Container mskc-core-relay-1 Healthy
 Container mskc-core-postgres-1 Healthy
 Container mskc-core-minimal-1 Starting
 Container mskc-core-minimal-1 Started
```

Check it: three containers healthy, ping, the MCP health check, and the licence line in the log.

```
$ docker compose -p mskc-core ps --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
SERVICE    STATUS                    PORTS
minimal    Up 13 seconds (healthy)   127.0.0.1:15045->3045/tcp, 127.0.0.1:15046->3046/tcp
postgres   Up 19 seconds (healthy)   5432/tcp
relay      Up 19 seconds (healthy)

$ curl -s http://127.0.0.1:15045/minimal/proof/v1/ping
{"code":200,"status":"OK","message":"pong"}

$ curl -s http://127.0.0.1:15046/minimal/mcp/ops/v1/health
{"listener":"mcp","status":"ok"}

$ docker compose -p mskc-core logs minimal | grep -c 'license file opened'
1
```

## Part 2. The MCP probe on 0.69.2: which builder operations have a tool, and what moved

The model step bootstraps the org/project/space over REST (server key; no org tool), mints the builder's MCP
token, and calls `tools/list` once: **116 tools** (115 on 0.62.13; the full list with schemas is saved as
`.state/mcp_tools.json`). Every tool the 0.62.13 run used still exists: `index_project_table`,
`create_permission_template`, `assign_table_permission`, `set_table_lock_mask`, `set_table_rls`,
`create_definition` / `update_definition` / `export_definition`, `create_access_token`,
`delete_access_token`, `list_access_tokens`, `meta_list_tables`, `auto_read_rows`, `auto_insert_rows`,
`auto_update_rows`, `call_api`, `start_ai_session`. New names on the session/audit family include
`read_my_audit_trail`, `list_ai_sessions`, `get_session_history`, `patch_access_token`,
`reconcile_access_token_roles`.

Findings that shaped this run's scripts (each proven in a step's check and listed in
[latest-minimal-notes.md](latest-minimal-notes.md)):

- **The standing session.** A bare `tools/call` with no `X-Session-Id` works; the server records it under a
  session of its own. `start_ai_session` still exists and still groups calls for the audit trail, and
  recording still requires the caller's role in the project's write list.
  *Correction 2026-12-07: the read list is enough; see [latest-minimal-notes.md](latest-minimal-notes.md).*
- **No `mcp:` prefix needed** on an MCP token's user id (the release title): the agent's token is minted as
  plain `lib-reminder` and works; the prefixed form still works too.
- **key_type gates each tool's semantic verb**, no longer the POST transport: `auto_read_rows` /
  `meta_list_tables` need `r`, `assign_table_permission` / `set_table_lock_mask` / `update_definition` need
  `u`. The 0.62.13 agent key `c---` cannot read; this run's agent key is `cr--`.
- **A token may not mint a broader token**: `create_access_token` with a key letter the presenting token
  lacks answers 400 `key_type may not grant a letter the presenting token lacks`.
- **Tables are auto-catalogued as DDL creates them**, fully locked (lock_mask 4095): a hidden table answers
  403 `locked for read for every caller`, not 412; only a name that does not exist in the database answers
  412. Governance therefore templates and locks the raw tables too ("no object stays bare" now includes them).
- `list_table_permission_assignments` requires `page_size`/`page_number`; `list_all_access_tokens` is still
  refused for the builder role; `read_org_audit_trail` is still refused for the agent; deleting a definition
  over MCP is still refused for the builder role (the project's delete role is admin only).
- The `ddl_*` family still exists (now with `ddl_mint_drop_token`); the chain keeps the schema in plain SQL
  by design - recorded as "tool exists, not used" in the coverage table.
