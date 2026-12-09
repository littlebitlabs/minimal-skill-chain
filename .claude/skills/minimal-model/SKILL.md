---
name: minimal-model
description: Chain step 2 - database role and database, org, project (registers the database), space, schema and seed in plain SQL, index what is served. Checks that the first table serves and that an altered table answers 417 until re-indexed. Needs backend-plan.yaml approved and the stack up.
---

# minimal-model — the model step

Read `.claude/skills/shared/reference.md` (§1–5, §8) and `backend-plan.yaml`. The stack is up (the
orchestrator's pre-flight, recorded in `docs/commands.md` part 1). Everything below lands in
**`scripts/02-model.sh`**: write it from this procedure with the plan's names, run it, and it must end
`all checks passed`. Scripts source `scripts/lib.sh` — on the first step, copy it from
`.claude/skills/shared/lib.sh`, fill `__STACK__`, `__MINIMAL_PORT__`, `__MCP_PORT__` (the plan's `stack:`),
`__ORG__`, `__PROJECT__`, `__SPACE__`, `__DB__` from the plan, and copy `shared/mcp.py` to `scripts/mcp.py`.
The ports have no default on purpose: every call must reach the plan's stack, never whatever listens on 3045.

## Procedure
1. Record the run's start: `state_put run_started "$(date -u +%Y-%m-%dT%H:%M:%SZ)"` (the audit trail outlives
   resets; later steps read only this run's rows).
2. **Logins and database** (plain Postgres, inside the stack): create the plan's `logins` — owner, api, app —
   each `LOGIN PASSWORD` from `secret <name>_password`, and the database owned by `logins.owner`.
   If a role exists, ALTER its password instead (never drop and recreate: pooled connections, §8.10).
3. **Org** — REST with the server key (`coverage` row: REST, "server-key operation, no MCP tool"). Body per
   reference §3; `project_create_roles: "admin"`.
4. **Project** — registers the database with **`logins.api`** (host `postgres`, `port` the string `"5432"`)
   and the role lists read `admin,builder`, write `admin,builder`, delete `admin` (the builder's MCP door needs
   read and write, §6). Create it **while the database is still empty** (clean order: tables created after
   registration are auto-catalogued fully locked, §8.6).
   Then the space (body is a list). Both REST: no token exists yet to speak MCP
   (coverage rows: "bootstrap - no credential channel yet").
5. **MCP on** for the space (`PATCH /space/mcp`, server key and `X-User-Id: sys:<admin>`, §3; coverage: REST,
   server-key operation), then the **builder's MCP token**: `POST /access/token` with five headers
   (`X-User-Id: <builder>` — a plain id, no
   `mcp:` prefix needed; `X-User-Roles: builder`), `{"roles": "builder", "key_type": "crud", "token_type": "mcp",
   "expires_in_days": 7}` → `.state/builder_<project>_token` (the default `MCP_TOKEN_FILE` in `lib.sh`). REST (bootstrap). Start an
   MCP session (`mcp.py start-session`) and `mcp.py tools` → write the full tool list with annotations to
   `.state/mcp_tools.json`; seed `docs/mcp-coverage.md` with its header. From here on, **every operation
   checks the tool list first** (MCP-first, §6).
6. **Schema, seed, grants** in plain SQL as `logins.owner`: write `db/schema.sql` (the plan's tables; ids
   that a rule binds are text; guards that are part of the shape — e.g. the plan's unique "none sold twice"
   constraint — live here), `db/seed.sql` (synthetic rows that make every later check decidable: each
   audience's visible set differs), `db/roles.sql` (grants: `api` SELECT on exactly what is served;
   `app` only what the actions touch). Run all three. One `sqlq` sanity count per table group.
7. **Index what is served, per object** (`POST /project/table/index?...&table=<t>` — probe MCP for an index
   tool first; else REST with a coverage row). Index only `audiences[].reads[].object`s of kind `table` and
   the plan's public tables — **never** run the project-level index and never index `hidden` tables (§8.6).
   Views come later (govern); a view indexed before it exists cannot happen — order is schema → index.
8. **Checks** (each an `expect`/`same` line):
   - the first served table answers 200 with a seeded row (`ps=1&pg=0`);
   - every `hidden` table answers **403** "locked for read for every caller" (auto-catalogued fully locked,
     §8.6) — and the governance sweep shows each at lock_mask 4095; a name that does not exist in the
     database answers **412**;
   - ALTER one served table (add a column), read it with `fc=<new column>` → **417**; re-index that one
     table → 200 and the column is there (retry once on a transient 417 "cached plan must not change result
     type" right after the re-index, §5).

## Output
`scripts/lib.sh`, `scripts/mcp.py`, `db/schema.sql`, `db/seed.sql`, `db/roles.sql`, `scripts/02-model.sh`
(ran clean), `.state/` entries (`run_started`, passwords, `builder_<project>_token`, `mcp_tools.json`),
`docs/mcp-coverage.md` seeded with the bootstrap rows.
