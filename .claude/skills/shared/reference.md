# Shared reference: how a backend is built on Minimal

Read this before any step skill. It is the procedure's ground truth, live-verified on **Minimal 0.69.2**
(minimal-setup 0.3.0, Relay 0.2.4) by this repo's library-lending run (2026-12-06); first established on
0.62.13 by three earlier hand-built concept repos —
`examples/library-lending/docs/latest-minimal-notes.md` records what moved between the two. Versions move: the verify skill re-runs
every check per upgrade.

Conventions used below: `$M` = `http://127.0.0.1:$MINIMAL_PORT` (the Minimal API), `$MCP` =
`http://127.0.0.1:$MCP_PORT/minimal/mcp/rpc/v1` (the MCP listener), `ORG`/`PROJECT`/`SPACE`/`DB` and every
name come from `backend-plan.yaml`, never from this file.

## 1. The stack

- The live instance is a fresh clone of `https://github.com/littlebitlabs/minimal-setup` **inside this repo**
  (git-ignored), set up per its README: `MINIMAL_PORT=<port> MCP_PORT=<port> ./setup.sh <slug> <license>
  <license-secret>` in `minimal-setup/compose/`, then `./fetch-binaries.sh`, then
  `docker compose -p $STACK up -d --build`.
- **Trap:** the compose file says `name: minimal-setup`, so a clone without `-p` is the SAME compose project
  as every other clone on the machine. Append `COMPOSE_PROJECT_NAME=$STACK` to `compose/.env` and pass
  `-p $STACK` on every docker compose call, no exceptions.
- Health: `GET $M/minimal/proof/v1/ping` → `pong`; `GET http://127.0.0.1:$MCP_PORT/minimal/mcp/ops/v1/health`
  → `{"listener":"mcp","status":"ok"}`; `docker compose -p $STACK logs minimal | grep -c 'license file opened'` → 1.
- The server key sits in `minimal-setup/compose/config/minimal.yml` (`server_key:`). Read it into a variable;
  never print it.
- Postgres is reached only inside the stack: `docker compose -p $STACK exec -T postgres psql -U <user> -d <db>`.
  The license files are the owner's: never copied into the repo, never printed, never committed.

## 2. Identity

- **Five headers** say who is calling: `X-Org-Id`, `X-Project-Id`, `X-Space-Id`, `X-User-Id`, `X-User-Roles`.
  Raw headers are for the trusted side (the builder, scripts); an app presents a **token** instead.
- Tokens: `POST $M/minimal/system/api/v1/access/token` with the five headers of the owner; body
  `{"name", "description", "roles", "key_type", "token_type", "expires_in_days"}`.
  `key_type` is four slots, `crud` (`-r--` read-only, `c---` create-only, …). `token_type`: `user` for a
  person's app, `mcp` for an agent. The answer's `access_token` is sent as `LB-Access-Token: <token>`;
  the five headers are then not needed. **A token overwrites `X-User-Id`:** a spoofed header beside a token
  still returns the token owner's rows. **`key_type` gates each MCP tool's semantic verb** (reads need `r`,
  updates `u`, …), not the POST transport — a read-and-act agent needs `cr--`. **A token may not mint a
  broader token**: `create_access_token` with a key letter the presenting token lacks → 400. An MCP token's
  user id is a plain string; the old `mcp:<name>` prefix is no longer needed (it still works).
- Roles are plain strings carried by the caller and bound by templates and role lists. There is no user table.

## 3. System API (base `$M/minimal/system/api/v1`)

| Operation | Call | Notes |
|---|---|---|
| Create org | `POST /org` | **Server key only**: headers `X-Server-Key`, `X-User-Id: sys:<admin>`, `X-User-Roles: admin`. Body: `org_id`, `name`, `abbreviation` (**5 chars max**), `admin_email`, `admin_name`, `address`, `state`, `country`, `pin_code`, `org_read_roles`, `org_write_roles`, `org_delete_roles`, `project_create_roles`. → 201 |
| Create project | `POST /project` | Five admin headers. Body: `org_id`, `project_id`, `name`, `abbreviation`, `description`, `database: [{host_details: [{host, port}], username, password, db_name, db_type: "postgres", ssl_mode: "disable"}]`, `project_read_roles`, `project_write_roles`, `project_delete_roles`. → 201. `port` is a **string** (`"5432"`): a number is refused (400). **Core then watches the registered database**: every table (not views) enters the catalog moments after its `CREATE TABLE`, fully locked (lock_mask 4095 — every verb, every channel). |
| Update project | `PUT /project` | e.g. role lists. → 200 |
| Create space | `POST /space` | Body is a **list**: `[{space_id, org_id, project_id, name, description, email}]` → 201 |
| MCP on for a space | `PATCH /space/mcp` | **Server key** + five headers, with `X-User-Id: sys:<admin>` (a plain id: 403 "requires a provisioning-system caller"); body `{space_id, org_id, project_id, enabled: true}` → 200 |
| Index whole project | `POST /project/index` | → 202 (async). Redundant now that tables are auto-catalogued (and its governance effect is untested on 0.69.2): do not use; index per object instead. |
| Index one object | `POST /project/table/index?db_type=postgres&schema=<db>&table=<t>` | → 200, `"indexed":"created"` or `"refreshed"`, `table_type` TABLE or VIEW, and the object's `lock_mask` (4091 after indexing: direct read open). Views enter the catalog **only** this way. Re-index after ALTER (a stale read answers 417). |
| Permission template | `POST /permission/template` | Body: `name`, `description`, and one role list per verb per channel: `auto_api_*_roles` (direct), `mcp_*_roles` (agent), `m2m_*_roles` (machine), each of `create/read/update/delete`; `override_similar_template_warning`. **An empty list means nobody.** → 201, `template_id` |
| Delete template | `DELETE /permission/template?template_id=<id>` | → 200 |
| Assign template | `PUT /project/table/permission` | `{db_type, schema, table, template_id}` → 200 |
| Table governance | `PUT /project/table/lock` | `{db_type, schema, table, table_<verb>_locked, mcp_<verb>_locked, m2m_<verb>_locked}` ×4 verbs, booleans. An auto-catalogued table: everything locked (4095); once indexed: only the direct read open (4091). → 200 |
| Row rule | `PUT /project/table/rls` | `{db_type, schema, table, rls_column_name, rls_header_key}`. → 200. Binds **one column of one indexed object to one header**. |
| Read a rule | `GET /project/table/rls?db_type=postgres&schema=<db>&table=<t>` | → 200, `rls_column_name` |
| Governance sweep | `GET /project/table/permission/all?ps=50&pg=0` | every catalogued object with template and locked ops |
| Tokens sweep | `GET /access/token/all?ps=50&pg=0` | name, owner, roles, key_type, expires_at |
| Audit trail | `GET /audit/logs?ps=<n>&pg=<p>` | five headers; every call, refused ones included, with `user_id`, `session_id`, `method`, `status_code`, `uri`, `start_epoch`. Rows outlive a reset: filter by a `run_started` timestamp from `.state/`. **Do not page through it** (0.69.2): pages overlap and skip rows (the order is not on a unique key), so a refused call can go unseen. Read one large page (`ps=5000` returned a 2,780-row trail whole) and filter by `user_id` / `start_epoch`. |
| Delete org | `DELETE /org` | **Server key** + `X-Org-Id`. Removes the org and everything under it in Minimal (not the database). |

Definitions live at **`$M/minimal/rest/definition/v1`** (not under system):
`POST` body is the YAML document itself (`Content-Type: application/x-yaml`) → 201 with `final_url` and
`definition_id`; `PUT` re-registers; `DELETE /<definition_id>` removes.

## 4. Serving data

- **Auto API** (direct channel): every indexed object the project's login can read is an endpoint:
  `GET $M/minimal/api/rest/auto/v1/<org-abbr>/<proj-abbr>/pg/<db_name>/<object>`
  Paging is mandatory: `ps=<size>&pg=<page0>`; columns `fc=a,b`; order `oy=col.as|.ds`; filters
  `<col>=eq.<val>` (also `gt`, `lt`, …); `format=json|csv|xml|yaml`. Writes: `POST` a **list** of rows
  (`[{"id": null, ...}]`), `PUT ...?set=col.value&id=eq.N`, answer `{"rows_affected": n}`.
- **Custom API** (definitions): `POST $M/minimal/api/rest/v1/<org-abbr>/<proj-abbr>/<uri>?version=1`.
- The path carries **abbreviations**, not ids. The registered login's grants decide what can be served at all.

## 5. Status codes that carry meaning

| Code | Means |
|---|---|
| 406 | GET without `ps`/`pg` — paging is mandatory |
| 417 | the catalog's shape is stale (ALTER without re-index: "unknown column") or the select cannot be formed. Right after an ALTER + re-index one pooled connection can answer a transient 417 "cached plan must not change result type": retry once |
| 412 | no table, view or materialized view of that name exists in the database at all. A hidden-but-existing table is auto-catalogued fully locked and answers **403**, not 412 — the hidden probe is the locked answer |
| 403 | the mask gate first: `this table is locked for <verb> for every caller`; once the verb is open, the role gate: `insufficient permissions: required [...], got [<roles>]` |
| 401 | the token gate: bad token, or `this token's key_type does not permit this HTTP method` |
| 424 | a definition's check step stopped the call; everything earlier rolled back |
| 400 | a refused rule, e.g. rls on `X-Org-Id` ("already has a meaning on every request") or a relation column |

## 6. MCP (the agent channel) — and the MCP-first rule

- Endpoint `$MCP`, JSON-RPC: `tools/list`, `tools/call`. Auth: `LB-Access-Token` (an `mcp`-type token).
  Sessions are standing: a bare `tools/call` with no session id works (the server records it under a session
  of its own). `start_ai_session {name, context}` still exists and still groups calls under one session id
  for the audit trail — use it for the agent's work so the trail reads as one session; client session glue is
  otherwise optional. **Recording needs the caller's role in the project's `project_read_roles`** or every
  call fails with "recording this call failed and nothing was executed". A task agent needs nothing more
  (0.69.2); the write list is for a trusted configuration agent (0.62.13 needed it for any agent).
- `scripts/mcp.py` is the client: `mcp.py start-session NAME CONTEXT`, `mcp.py tools`,
  `mcp.py call TOOL 'JSON'`. Env: `MCP_URL`, `MCP_TOKEN_FILE`, `TRANSCRIPT`.
- Tools seen on 0.69.2 (116 in all): `start_ai_session`, `meta_list_tables` (names every relation, names
  only), `auto_read_rows`, `auto_insert_rows` (rows into a view omit `id`), `auto_update_rows` (`set` is a
  string, `"status.closed"`), `call_api` (a definition by its stored path `<org-abbr>/<proj-abbr>/<uri>`),
  `create_definition`, `get_definition` (masks the login's password), `export_definition` (**does not** mask
  it), `update_definition`, `create_permission_template`, `assign_table_permission`, `set_table_lock_mask`,
  `clear_table_rls`, `set_table_visibility`, `create_access_token` (key type `crud`),
  `list_table_permission_assignments` (requires `page_size`/`page_number`), plus a session/audit/token family
  (`read_my_audit_trail`, `list_ai_sessions`, `get_session_history`, `patch_access_token`,
  `reconcile_access_token_roles`) and a `ddl_*` family (the chain keeps DDL in plain SQL by design).
  Refused for the builder role: `list_all_access_tokens`, `read_org_audit_trail`, `delete_definition`
  (deleting needs the project's delete role — delete over REST as admin).
- Each tool is gated by the token's `key_type` on its **semantic verb**: `meta_list_tables`/`auto_read_rows`/
  `get_definition`/`export_definition` need `r`; `call_api`/`create_*` need `c`; `assign_table_permission`/
  `set_table_lock_mask`/`update_definition` need `u`; `delete_*` need `d`. A refusal is 401
  "this token's key_type does not permit this HTTP method".
- An MCP **write** also needs the **direct** channel's verb open in table governance (the write tools ride the
  Auto API route). An MCP read needs the direct read verb open, with the template naming nobody for direct.
- **MCP-first:** the builder does every operation over MCP where a tool exists, and falls back to REST only
  where none exists, the tool is refused, or no credential channel exists yet (bootstrap). Every operation
  appends one row to `docs/mcp-coverage.md`: operation, channel used, tool or endpoint, and — for a fallback —
  the reason with the refusal's real answer. Known REST-only: creating the org (server key), enabling MCP on a
  space (server key), the audit read.
- The builder's own MCP door: a token per project (tokens are project-bound), role `builder`, `builder` in
  that project's read+write role lists. The go-live skill deletes the builder's tokens: the chain leaves no
  standing door.

## 7. Definitions (Custom API YAML)

Shape (every field matters; `__NAME__` placeholders are filled from `.state/` at register time, never stored):

```yaml
identifiers:            # where it lives; a NUMERIC user_id must be quoted
  org_id: <org>
  project_id: <project>
  feature_id: <group>
  space_id: <space>
  user_id: <builder-id>
permission:             # roles that may call it on the direct channel; the agent's action names only the builder = no human door
  - <role>
mcp:                    # only on a definition exposed to an agent
  enabled: true
  mcp_roles: [<agent-role>]
  requires_approval: false
http:
  uri: <feature/action>
  method: post
  version: "1"
  input_type: json
logic:                  # ordered steps, one transaction: all succeed or everything rolls back
  - lua: who            # identity comes from the caller, never the body
    code: |
      function min_main()
        return { user_id = input["X-User-Id"] }
      end
    omit: true
  - sql: >-             # the CLAIM comes first: one statement takes the row only if still claimable
      UPDATE ... SET ... WHERE id = ?:id AND status = '<claimable>' RETURNING id
    omit: true
  - lua: check          # a failing check stops the call (424) and rolls earlier writes back
    code: |
      function min_main()
        if #step_1 == 0 then error("<why it was refused>") end
        return { computed = ... }   -- computed values come from steps, never the body
      end
    omit: true
  - sql: >-
      INSERT ... VALUES (?:id, ?:computed) RETURNING id
config:
  rollback_version: "1"
  coalesce: false       # true would collapse identical concurrent calls into one: never for a race-guarded call
  cache_result: false
database:               # the definition runs with a NARROW login, not the owner
  type: postgres
  username: <narrow-login>
  password: __PASSWORD__
  name: <db>
  ssl_mode: ""
  timeout_secs: 30
  idle_timeout_secs: 600
  query_timeout_secs: 60
  max_open_connections: 5
  max_idle_connections: 2
  machine:
    - host: postgres
      port: "5432"
```

- `?:name` reads a key from the body or an earlier step's returned map; `step_N` in Lua is step N's rows
  (0-based). `omit: true` keeps a step's rows out of the answer.
- The shape above registers cleanly on 0.69.2, but the answer carries a `deprecated` list naming legacy
  `database` fields (`ssl_mode`, `timeout_secs`, …): expect that note, and expect those knobs to go.
- The claim-first shape plus a unique index is the concurrency story; prove both with the race harness AND
  its negative control (a run with the guard off that shows the double win — a harness that cannot fail
  proves nothing).

## 8. Hard limits (live-verified; the plan must respect them)

1. A row rule binds ONE column of ONE indexed object to ONE header. One rule per object.
2. `X-Org-Id` (and project/space/roles) are refused as rule headers — 400. `X-User-Id` is the only identity
   header; a token overwrites it.
3. A header of your own (`X-Company-Id`) is a filter the caller picks: forgeable, and gateways pass it. Never
   key a tenant on it. The tenant is found through the person: a view joins the membership/assignment table
   and the rule binds its viewer column to `X-User-Id`.
4. A rule cannot follow a relation (`trips.rider_id` → 400) or a literal/date: a view carries them.
5. Views are indexed one by one (the project-level index catalogs tables only).
6. Core auto-catalogues every table as DDL creates it, **fully locked** (lock_mask 4095). "Hidden" still
   means never indexed and never granted to the serving login, but the probe is **403** "locked for read for
   every caller", not 412 (only a name that does not exist in the database answers 412). The go-live sweep
   must template and lock the auto-catalogued raw tables too: "no object stays bare" includes them. Views are
   NOT auto-catalogued; they enter per `index_project_table` only (see 5).
7. Org abbreviation: 5 characters at most. Auto API paths carry abbreviations.
8. A numeric `user_id` in a definition's identifiers must be quoted in the YAML.
9. A task agent goes in its project's **read list only** (0.69.2). Then `create_definition`,
   `create_permission_template` and `export_definition` answer 403, and with a `cr--` key the u-class tools
   answer 401 and it cannot mint a broader token (400). In the write list it could export the action's
   database password and run its own query with it. Still **never trust Minimal's rules alone to bound an
   agent; its database login is the final line**: a project of its own, a narrow login, row security for
   which rows it sees, triggers keyed on `session_user` with a pinned `search_path` (schema-qualified names,
   `pg_temp` last) plus unique indexes; its definitions' `permission` names only the builder. Prove the
   database line with a what-if: a rule-free variant of the agent's YAML, registered by the builder, must
   still be held.
10. Audit rows outlive a reset: filter by the run's start timestamp. Never drop and recreate a database role
    (pooled connections keep the old one); ALTER the password instead.
11. Composite foreign keys `(x_id, tenant_id)` make the database refuse cross-tenant references.
12. The builder's door to Core from inside the stack: `docker compose -p $STACK exec minimal curl http://localhost:3045/...`.
    On macOS, python cannot resolve `*.localhost`; curl can.

## 9. Secrets and the record

- `umask 077`. Ids, passwords and tokens go to `.state/<name>` (git-ignored), read back with `state_get`.
  The transcript helpers mask every secret (`$SERVER_KEY`, `$..._PASSWORD`, `$TOKEN`) before a byte is
  written. Nothing in `docs/`, the scripts, or a commit ever carries one; check `git log -p` for leaks before
  finishing.
- Every step script sources `scripts/lib.sh`: `chapter`/`step` narrate, `req` + `expect`/`has`/`same` check
  (one `ok`/`FAIL` line each), `finish` exits non-zero on any FAIL. Every command lands in the transcript
  (`docs/commands.md` is part 1: the look-around and the stack; `docs/transcript.md` is the steps' record,
  written by `scripts/run-all.sh`).
- Port discipline: check `lsof -nP -iTCP -sTCP:LISTEN` before binding; own compose project name, `-p` always;
  never touch another stack, volume or compose project; never prune.
