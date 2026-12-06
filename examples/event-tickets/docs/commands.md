# Command record: every command, in the order it was run

Event-tickets backend built by the skill chain, 2026-11-19. Everything below ran for real on a Mac
(Apple Silicon, Docker Compose v2). Output is trimmed (`... (trimmed)`); secrets are never shown (the server
key, passwords and tokens are masked or read from files; the names and paths of unrelated stacks in the
look-around are masked too). Part 1 is the look around and the setup of Minimal;
part 2 is the MCP probe (which builder operations have a tool); the step scripts' own commands and answers
are in [transcript.md](transcript.md); the MCP coverage table is [mcp-coverage.md](mcp-coverage.md).

## Part 1. Look before you start, then set up Minimal on its own name and ports

Other Minimal stacks live on this machine, so look first: which compose projects exist, which containers
run, how much memory is in use, which ports are taken. Their names and paths are not this repo's to
publish, so they are masked below (`other-N`, `<masked>`); statuses and ports are real.

```
$ docker compose ls -a
NAME                STATUS              CONFIG FILES
other-1-core        exited(3)           <masked>/minimal-setup/compose/docker-compose.yml
other-1-pitstop     exited(13)          <masked>/pitstop/docker-compose.yml,...
other-2-core        exited(3)           <masked>/minimal-setup/compose/docker-compose.yml
other-2-pitstop     exited(13)          <masked>/pitstop/docker-compose.yml
other-3-core        exited(3)           <masked>/minimal-setup/compose/docker-compose.yml
other-3-pitstop     exited(13)          <masked>/pitstop/docker-compose.yml
other-4             running(3)          <masked>/minimal-setup/compose/docker-compose.yml
other-5             exited(3)           <masked>/minimal-setup/compose/docker-compose.yml
other-6             exited(13)          <masked>/docker-compose.yml
other-7-core        exited(3)           <masked>/minimal-setup/compose/docker-compose.yml
other-7-pitstop     exited(13)          <masked>/pitstop/docker-compose.yml
other-8-core        exited(3)           <masked>/minimal-setup/compose/docker-compose.yml
other-8-pitstop     exited(13)          <masked>/pitstop/docker-compose.yml,...
```

```
$ docker ps --format '{{.Names}} | {{.Ports}} | {{.Status}}'
other-4-minimal-1 | 127.0.0.1:13045->3045/tcp, 127.0.0.1:13046->3046/tcp | Up 4 hours (healthy)
other-4-postgres-1 | 5432/tcp | Up 4 hours (healthy)
other-4-relay-1 |  | Up 4 hours (healthy)
```

```
$ docker stats --no-stream --format '{{.Name}} {{.MemUsage}}'
other-4-minimal-1 80.15MiB / 7.748GiB
other-4-postgres-1 92.62MiB / 7.748GiB
other-4-relay-1 109MiB / 7.748GiB
```

```
$ lsof -nP -iTCP -sTCP:LISTEN | grep -E ':149[0-9]{2} ' || echo 'nothing listens on 14900-14999'
nothing listens on 14900-14999
```

Clone the public setup repository into this folder (git-ignored).

```
$ git clone https://github.com/littlebitlabs/minimal-setup.git
Cloning into 'minimal-setup'...
$ cd minimal-setup && git log -1 --format='%h %ad %s' --date=short
91a34c7 2026-11-04 Release 0.2.2
```

Run setup on this repo's own ports (14945 for the API, 14946 for MCP), with the two licence files from where
the owner keeps them (paths shown as the documentation placeholder). Everything it writes (`.env`, `config/`,
`license/`) is git-ignored.

```
$ cd compose && MINIMAL_PORT=14945 MCP_PORT=14946 ./setup.sh <slug> /path/to/minimal-license-<slug>.json \
    /path/to/minimal-license-secret-<slug>.json
setup done. Next:
  ./fetch-binaries.sh
  docker compose up -d --build        (prefix with sudo if your user is not in the docker group)
Server key for the client UI:  grep -m1 server_key config/minimal.yml
MCP server (on by default): http://127.0.0.1:14946/minimal/mcp/rpc/v1   health: .../minimal/mcp/ops/v1/health   needs an access token, see guides/mcp.md
```

The compose file starts with `name: minimal-setup`, so a clone without its own name is the SAME compose
project as every other clone on this machine. Give the stack its own name; every later command also passes
`-p tixc-core`.

```
$ echo COMPOSE_PROJECT_NAME=tixc-core >> .env && docker compose config | grep '^name:'
name: tixc-core
```

Fetch the binaries (each one is checked against a pinned SHA-256).

```
$ ./fetch-binaries.sh
minimal 0.62.13-2-g2b26815: installed in minimal/bin/linux-arm64
relay 0.2.3: installed in relay/bin/linux-arm64
minimal-schema 0.62.13: installed in schema/
```

Start the stack (first run builds three images; always with -p).

```
$ docker compose -p tixc-core up -d --build
 ... (trimmed)
 Container tixc-core-relay-1 Healthy 
 Container tixc-core-postgres-1 Healthy 
 Container tixc-core-minimal-1 Starting 
 Container tixc-core-minimal-1 Started
```

Check it: three containers healthy, ping, the MCP health check, and the licence line in the log.

```
$ docker compose -p tixc-core ps --format 'table {{.Service}}\t{{.Status}}\t{{.Ports}}'
SERVICE    STATUS                    PORTS
minimal    Up 13 seconds (healthy)   127.0.0.1:14945->3045/tcp, 127.0.0.1:14946->3046/tcp
postgres   Up 19 seconds (healthy)   5432/tcp
relay      Up 19 seconds (healthy)   

$ curl -s http://127.0.0.1:14945/minimal/proof/v1/ping
{"code":200,"status":"OK","message":"pong"}

$ curl -s http://127.0.0.1:14946/minimal/mcp/ops/v1/health
{"listener":"mcp","status":"ok"}

$ docker compose -p tixc-core logs minimal | grep -c 'license file opened'
1
```

## Part 2. The MCP probe: which builder operations have a tool

Before writing the step scripts, a throwaway org (`probe`, with a throwaway database and login) was
bootstrapped over REST — org, project, space, MCP enabled for the space, one `builder`-role MCP token —
to call `tools/list` once. The full list (115 tools, names, annotations and input schemas) is saved by the
model step as `.state/mcp_tools.json`; the step scripts were then written against it, and every operation's
channel is recorded in [mcp-coverage.md](mcp-coverage.md).

```
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/org' -H 'X-Server-Key: $SERVER_KEY' ... -d '{"org_id":"probe",...}'
# -> 201 {"org_id": "probe", "note":"please keep this ID saved"}
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/project' ... -d '{"project_id":"p1","database":[{..."db_name":"probe"...}],...}'
# -> 201 {"org_id":"probe", "project_id":"p1"}
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/space' ... -d '[{"space_id":"dev",...}]'
# -> 201
$ curl -s -X PATCH 'http://127.0.0.1:3045/minimal/system/api/v1/space/mcp' -H 'X-Server-Key: $SERVER_KEY' ... -d '{"space_id":"dev","org_id":"probe","project_id":"p1","enabled":true}'
# -> 200 {"org_id": "probe", "project_id": "p1", "space_id": "dev", "mcp_enabled": true}
$ curl -s -X POST 'http://127.0.0.1:3045/minimal/system/api/v1/access/token' -H 'X-User-Id: mcp:probe-builder' -H 'X-User-Roles: builder' ... -d '{"name":"probe-builder","roles":"builder","key_type":"crud","token_type":"mcp","expires_in_days":1}'
# -> 201 (an MCP token for a role named builder: no admin needed to hold a token)
$ curl -s -X POST 'http://127.0.0.1:3046/minimal/mcp/rpc/v1' -H 'LB-Access-Token: $TOKEN' -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
# -> 115 tools
```

Findings that shaped the scripts:
- `create_project`, `create_spaces`, `update_project`, `index_project_table`, `set_table_rls`,
  `create_permission_template`, `assign_table_permission` (+ bulk forms), `set_table_lock_mask`,
  `create_definition`/`update_definition`/`export_definition`, `create_access_token`, `delete_access_token`,
  `list_table_permission_assignments`, `get_table_rls`, `list_hidden_tables`, `read_org_audit_trail`,
  `list_all_access_tokens` all exist as tools — far more than the agent runtime set.
- No org-creation tool, and enabling MCP on a space is a server-key call: both stay REST.
- `create_access_token` has no owner input: a token is minted for the CALLER, so an audience's token
  (a fan's read-only token) cannot be minted by the builder over MCP; the audience's own REST call issues it.
- Tools carry no org/project inputs (beyond `create_project`'s optional `project_id`): they act in the
  token's project, so the builder holds one MCP token per project.
- A `ddl_*` family exists (`ddl_execute_run`, `ddl_create_database`, ...): schema changes could travel over
  MCP. The chain keeps the schema in plain SQL (psql) by design — the database stays yours — and records
  this as "tool exists, not used" in the coverage table.

The probe org, database and login were then deleted (`DELETE /org` with the server key; `DROP DATABASE probe
WITH (FORCE); DROP ROLE probe`), Minimal restarted, ping checked: the real run starts clean.
