---
name: minimal-reset
description: Start over - delete the plan's org (everything under it in Minimal), drop its database and logins, restart Minimal (it keeps row scopes in memory), clear .state/. Touches only the plan's names, nothing else on the machine.
---

# minimal-reset — start over

Read the plan's names. Write **`scripts/99-reset.sh`**; it refuses to run without `--yes`.

## Procedure (the script)
1. `TRANSCRIPT=off` then source lib.
2. Guard: `[ "$1" = --yes ]` or print what it WOULD delete (org, db, logins, `.state/`) and exit 1.
3. `DELETE /org` with the **server key** and `X-Org-Id` = the plan's org (REST: server-key operation).
   This removes both projects and everything Minimal holds for them.
4. Drop the database `WITH (FORCE)` and every plan login (`DROP ROLE IF EXISTS ...` each) as postgres.
5. `docker compose -p $STACK restart minimal` and wait for ping: Minimal keeps row scopes and pooled
   connections in memory; a new org of the same name must start clean.
6. Clear `.state/` **except** the database owner's password (Minimal may still hold the old project's
   connection config in memory until the restart completes; keeping the password lets a re-run reuse it
   deterministically): `find "$STATE" -mindepth 1 ! -name <owner>_password -delete`.

## Hard limits
Only the plan's names. Never another org, database, role, stack, volume or compose project; never prune;
never `rm -rf` outside `.state/`. The audit trail is Minimal's and survives (filter later runs by
`run_started`).
