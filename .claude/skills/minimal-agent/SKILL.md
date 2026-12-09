---
name: minimal-agent
description: Chain step 6 - an AI agent over MCP, bounded by its database login, never by rules it can rewrite. A project of its own, narrow logins, triggers keyed on session_user with a pinned search_path, unique indexes, one governed action exposed over MCP. Checks the agent's reads, its limits (a cap, where the plan has one), the escalations (Minimal's key_type gate refuses them, and Postgres holds even a rule-free definition), and the audit record.
---

# minimal-agent — the agent step

Read `shared/reference.md` §6–8 (especially §8.9) and the plan's `agent`, `agent_project`. Write
**`scripts/06-agents.sh`**, run it, `all checks passed`.

**Why this shape:** a task agent gets its role in its project's **read list only**. That is enough for its
calls to be recorded, and it cannot add definitions or templates, or export a definition (the one tool that
returns a database password). Never put a task agent in the write list: the write role is for a trusted
configuration agent, and with it an agent can run its own query on the action's login. (0.62.13 needed the
write list; on that version only, add it and treat the database login as readable by the agent.) The agent
still gets a **project of its own**, and what finally bounds it is **Postgres**: a read login that sees only
the agent's views, an action login that row security, triggers and unique indexes hold. This step proves both
layers: what it may do, Minimal's refusals when it tries more, and that the database line holds even when
the YAML's rules are gone.

## Procedure
1. **The agent's world in the database** (`db/agent.sql`, run as owner; logins created with `secret`
   passwords first): the plan's agent views (read-only, `GRANT SELECT` to `logins.agent_read`); for the
   action login `logins.agent_act`: SELECT on the two tables the action touches, column-level
   UPDATE/INSERT grants only, sequence USAGE. Grants name tables, not rows, so add **row security**: the action
   login sees only the rows it may act on (`CREATE POLICY ... USING (current_user <> '<agent_act>' OR <the
   rows it may act on>)`). Then the **triggers**: keyed `session_user = '<agent_act>'`,
   `SET search_path = pg_catalog, public, pg_temp`, schema-qualified table names (a temp table must not
   stand in — check it), enforcing the plan's `agent.triggers` (for example the claim shape, a cap, kind
   restrictions); the plan's `agent.unique` indexes are already in `db/guards.sql` or added here.
2. **Straight-to-Postgres checks** (`psql_try`, before Minimal is even involved): agent_read reads a view →
   rows; reads a raw table → `permission denied`; writes a view → denied. agent_act: counts zero rows outside
   the ones it may act on; each trigger message in
   turn, one per line of the plan's `agent.triggers` (for example wrong kind, above a cap, not claimed first,
   more than the source row), and the temp-table shadowing
   attempt → the trigger still refuses.
3. **The agent's project**: REST/MCP per probe — create the project registering `logins.agent_read`,
   read list `admin,builder,<agent role>`, **write list `admin,builder`**, delete
   `admin` only. A space; MCP on for it (server key, coverage row). Every table enters the catalog fully
   locked on its own (§8.6): wait until the catalog answers, then index the agent views per object.
4. **Its governance**: an `agent-read` template (the agent role in **mcp_read** AND the direct read verb
   open with direct roles empty — an MCP read rides the direct verb, §6); a `none` template for every raw
   table; locks: views direct-read+agent-read open, everything else locked on every channel.
5. **The agent's token**: `token_type: mcp`, `key_type: cr--` (`r` to read its views, `c` to call its
   action — key_type gates each tool's verb, §2), a plain user id (no `mcp:` prefix needed), roles = the
   agent role only, 7 days → `.state/agent_token`. A **builder token for this project** too (the builder's
   own MCP door here) → `.state/builder_<agent project>_token`.
6. **The role-list proof**: take the agent role out of the project's read list (`PUT /project`) → a fresh
   `start_ai_session` with the agent token fails with "caller does not hold a role permitted to write
   sessions", AND a bare `tools/call` fails with the recording error (sessions are standing, §6 — the role
   gate must hold both doors); put it back.
7. **The governed action**: the plan's agent definition in THIS project — `mcp.enabled: true`,
   `mcp_roles: [<agent role>]`, `permission: [builder]` (no human door), runs with `logins.agent_act`,
   claim-first, the plan's limits (a cap, if it names one) in the SQL. Register (MCP-first; coverage row).
8. **The agent at work** (one session for the whole chapter — `start_ai_session` groups it on the audit
   trail, §6 — via `mcp.py` with `.state/agent_token`; also prove once that a bare `tools/call` with no
   session id works, the standing session):
   - `meta_list_tables` (names only — note it names every relation);
   - `auto_read_rows` on each agent view → rows; on a raw table → refused (403 locked — raw tables sit at
     lock_mask 4095 in this project);
   - `call_api` the action on a target it may act on → ok; `sqlq` the written row;
   - a target it may not act on (wrong kind, not claimed first) → refused, nothing written; and, if the plan
     names a numeric cap: above it → refused, nothing written; exactly at it → ok;
   - a second call on the same target → refused (the unique index / claim);
   - **the race**, if the plan gives the action a `race:`: the same call from N callers at once, exactly one
     wins. Add the action to the logic step's `scripts/race.py` (`race.py <action> <rounds>`), save
     `docs/race-<action>.out.txt`, `ok` only on "N of N rounds had exactly one winner"; its negative control
     joins `scripts/race-unguarded.sh` (the `-unguarded` variant, guards off, the double win must appear,
     guards back);
   - `auto_update_rows` / delete attempts on views and tables → refused.
9. **The escalations** (the step that earns the chapter): as the agent, every door in turn —
   - `create_access_token` asking for a wider key → **400** "key_type may not grant a letter the presenting
     token lacks";
   - `set_table_lock_mask` / `assign_table_permission` / `update_definition` → **401** key_type (u-class
     tools, and its key has no `u`);
   - `create_permission_template` / `create_definition` (the agent's own query on the action's login) →
     **403** "does not hold a role permitted";
   - `export_definition` → **403**, so it never sees a database password;
   - then the database line, with Minimal's rules out of the way entirely: the BUILDER registers a what-if,
     the agent's YAML with the guard SQL stripped, and the call that breaks the rule → **row security or the
     trigger refuses** (424), rows unchanged (`same`). The builder puts the definition back.
10. **The audit record**: REST `GET /audit/logs` (refused over MCP — coverage row), filter `user_id` = the
    agent, `session_id` = the latest, `start_epoch` ≥ `run_started`, read in ONE large page (§3: paging the
    trail can skip rows): the reads, the action's writes, every refused call and every refused escalation are
    all there under one session id (`same` on the expected set).

## Output
`db/agent.sql`, `definitions/<agent action>.yaml`, `scripts/06-agents.sh` (ran clean), `.state/agent_token`,
coverage rows (the agent-channel rows are the MCP-first core of the whole probe).
