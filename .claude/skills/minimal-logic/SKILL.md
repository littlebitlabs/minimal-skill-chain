---
name: minimal-logic
description: Chain step 5 - the moment that matters as YAML definitions. CHECK constraints, a narrow app login, ordered SQL/Lua steps that succeed or fail together, identity from the caller, claim-first updates. Checks the 424 rollback, that the body cannot override identity or computed values, the race harness with exactly one winner per round, and its negative control.
---

# minimal-logic — the logic step

Read `shared/reference.md` §5, §7 and the plan's `actions`, `logins`. Write **`scripts/05-logic.sh`**, the
definitions, the guards and the race harness; run it; `all checks passed`.

## Procedure
1. **Guards in the database** (`db/guards.sql`, run as owner): CHECK constraints on every status/amount/range
   the plan names, and the plan's unique indexes (partial where the plan says, e.g. one refund per order).
   The API is not the only way in; the database holds the line whoever writes.
2. **The app login**: `secret <app>_password`; CREATE/ALTER ROLE (never drop, §8.10); grants per plan
   `logins.app` — exactly the tables the actions touch, verb by verb (column-level where the plan says).
3. **Definitions** (`definitions/<name>.yaml`, one per plan action, reference §7 shape):
   - `identifiers.user_id` = the builder id (quote it if numeric); `permission` = the plan's caller role.
   - Step 1: lua `who` → identity from `input["X-User-Id"]`, never a body field.
   - The **claim comes first**: one `UPDATE ... WHERE <still claimable> RETURNING`, `omit: true`.
   - A lua `check` step turns an empty claim into `error("<plain reason>")` → the caller sees **424** and
     everything before is rolled back. Computed values (prices, totals) come from step results, not the body.
   - Then the writes, last one un-omitted (the answer).
   - `config`: `rollback_version: "1"`, `coalesce: false` (never collapse racing calls), `cache_result: false`.
   - `database`: `logins.app`, password placeholder `__NAME__` filled from `.state/<name>` at register time
     (`render FILE` from `lib.sh` prints the YAML filled), host `postgres`, port `"5432"`.
   - Register **MCP-first**: `create_definition {document: <yaml string>}` through the builder session;
     fallback REST `POST /minimal/rest/definition/v1` (`Content-Type: application/x-yaml`); coverage row
     either way. `has` the `final_url`.
4. **The happy path** as the plan's caller (raw headers, custom URI `?version=1`) → 201; `sqlq` the written
   rows (`same` each).
5. **Checks**:
   - the caller is the caller: a body carrying someone else's id / a different amount → 201 but the row
     belongs to the caller at the definition's price (`same` from `sqlq`);
   - bad input (out of range, unknown target) → **424** and row counts unchanged;
   - a failing LATER step rolls back the earlier claim (engineer one: a second caller state that passes the
     claim but fails a later check) → 424, claim undone;
   - the wrong role calling → **403**;
   - **the race**: write `scripts/race.py` (pattern: every racer opens a connection, waits at a barrier,
     sends together; a round passes when exactly one call answers 201 and the database agrees — owner, busy
     set, exactly one written row). Run the plan's `race.rounds`; the script writes `docs/race.out.txt`;
     `ok` only on "N of N rounds had exactly one winner";
   - **the negative control** (`scripts/race-unguarded.sh`): register the `-unguarded` variant (check in one
     step, write in the next — the shape that LOOKS right), switch the database guards off for the run
     (DROP the unique index, DISABLE the triggers), race it, and **the double win must appear** (`ok` when
     at least one round has two winners); then delete the variant, remove its rows, put every guard back and
     prove they are back. A harness that cannot fail proves nothing.
   - **the login's limits are the database's**: `psql_try` as `logins.app` outside its grants (read a
     forbidden table, update a forbidden column) → `permission denied`.

## Output
`db/guards.sql`, `definitions/*.yaml` (+ `-unguarded` variants), `scripts/05-logic.sh`, `scripts/race.py`,
`scripts/race-unguarded.sh` (all ran clean), `docs/race.out.txt`, `docs/race-unguarded.out.txt`, coverage rows.
