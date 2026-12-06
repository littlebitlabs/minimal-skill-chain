# What changed: Minimal Core 0.69.2 vs the 0.62.13 baseline

The chain's second full run (library lending, 2026-12-06, Core **0.69.2**, minimal-setup 0.3.0, Relay 0.2.4)
against the pinned reference (event tickets, 2026-11-19, Core **0.62.13**, minimal-setup 0.2.2, Relay 0.2.3,
`examples/event-tickets/`). Every divergence below was found by a failing check and is now encoded in this
run's scripts; the baseline's 28-claim table was the regression suite, as the spec intended.

## 1. Tables are auto-catalogued as DDL creates them (fully locked)

On 0.62.13 a table entered a project's catalog only when indexed (or on project create/update), so a hidden
table answered **412 "not in the catalog"**. On 0.69.2 Core watches the registered database: every table
appears in the catalog moments after `CREATE TABLE`, with **lock_mask 4095** (every verb, every channel
locked, read included). Consequences:

- A hidden table answers **403 "this table is locked for read for every caller"**, not 412. Only a name that
  does not exist in the database still answers 412 ("no table, view, or materialized view named ...").
- "Never indexed = never served" still holds (locked-by-default is the stronger default), but the go-live
  sweep must now template and lock the raw tables too: **"no object stays bare" includes auto-catalogued
  tables** (this run: lending 10/10 objects templated, reminders 9/9).
- §8.6's worry (project create/update re-cataloguing with default governance) is mostly moot: the catalog is
  always complete, and the default is fully locked.
- Views are NOT auto-catalogued; they still enter per `index_project_table` (unchanged).

## 2. MCP: the standing session

On 0.62.13 every `tools/call` had to ride a session: `start_ai_session` first, then `X-Session-Id` on each
call, or the call failed with "recording this call failed and nothing was executed". On 0.69.2 a **bare
`tools/call` with no session id works** - the server records it under a session of its own. `start_ai_session`
still exists and still groups calls under one session id for the audit trail (this run's agent work is one
session on the trail), and recording still requires the caller's role in the project's **write list**: with
the role removed, `start_ai_session` answers "caller does not hold a role permitted to write sessions in this
project" and a bare call fails with the recording error. Client session glue (the `.session` file dance in
`scripts/mcp.py`) is now optional.

## 3. MCP: token user ids need no prefix

The 0.3.0 release title. An MCP token can be minted with a plain user id (`lib-reminder`); the old
`mcp:<name>` convention still works. The agent token in this run is unprefixed to prove it.

## 4. key_type now gates each MCP tool's semantic verb (was: the POST transport)

On 0.62.13 "MCP rides on POST, so an MCP token needs `c`" - a `c---` token could read over MCP. On 0.69.2
the key letters map to each tool's own verb:

- `meta_list_tables`, `auto_read_rows`, `get_definition`, `export_definition` need **r**;
- `call_api` (a POST definition), `create_permission_template`, `create_access_token` need **c**;
- `assign_table_permission`, `set_table_lock_mask`, `update_definition` need **u**;
- `delete_access_token`, `delete_definition` need **d**.

A refusal is 401 "this token's key_type does not permit this HTTP method". A read-and-act agent therefore
needs **cr--** (this run's agent key; the baseline's was `c---`).

## 5. A token cannot mint a broader token

`create_access_token` with a key letter the presenting token lacks is refused:
400 **"key_type may not grant a letter the presenting token lacks"**. Together with §4 this closes the
0.62.13 finding that an agent whose role is in the project write list could loosen its own project's rules
over MCP (baseline claims A5/A6): on 0.69.2 the agent's `cr--` key cannot call the u-class governance tools,
cannot rewrite its definition (`update_definition` → 401), and cannot widen its own key. What it still can
do: create templates (a `c` operation - harmless until assigned) and read its definition's login password via
`export_definition` (unchanged - the reason the login stays narrow). The database login remains the final
line and this run re-proves it: a rule-free YAML registered as a what-if is still held by the trigger.

## 6. Refusal order and messages

- A fresh/locked table's write or read refusal now comes from the **mask gate** first: 403 "this table is
  locked for `<verb>` for every caller" (0.62.13 answered "insufficient permissions ... got [role]"). The
  role message appears only once the verb is open and the template does not list the caller's role
  (unchanged there: "insufficient permissions for this operation on this table, got [member]").
- Custom-API role refusals now name the requirement: "insufficient permissions: required [member], got
  [librarian]".
- `index_project_table` answers now carry the object's `lock_mask` (4091 after indexing: direct read open).
- `create_definition`/`update_definition` answer with a `deprecated` list naming legacy database fields
  (`database.ssl_mode`, `database.timeout_secs`, ...): the definition shape in reference §7 still registers
  cleanly, but those knobs are on their way out.

## 7. Small operational gotchas

- Right after an ALTER + re-index, one pooled connection can answer a transient 417 "cached plan must not
  change result type (SQLSTATE 0A000)"; the next request is clean (`scripts/02-model.sh` retries once).
- `list_table_permission_assignments` now requires `page_size`/`page_number`.
- 116 tools on `tools/list` (115 on 0.62.13); new session/audit/token names include `read_my_audit_trail`,
  `list_ai_sessions`, `patch_access_token`, `reconcile_access_token_roles`, `ddl_mint_drop_token`.
- Unchanged: the 406 paging refusal, the 417 stale-shape answer, the 400s on relation/X-Org-Id row rules,
  the forgeable raw header vs token, CSV column order not following `fc`, `list_all_access_tokens` refused
  for the builder, `read_org_audit_trail` refused for the agent, definition delete refused for the builder
  role over MCP, org creation and space-MCP enable staying server-key REST.
