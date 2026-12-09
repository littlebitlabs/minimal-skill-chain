---
name: minimal-govern
description: Chain step 4 - who may do what. Permission templates (a role list per verb per channel), table governance (which verbs are open at all), row rules where the plan says, views where a rule cannot carry the scope, hidden tables stay hidden. Checks each audience's visible row ids against the plan exactly, the refused X-Org-Id rule, and that a spoofed X-User-Id loses to a token.
---

# minimal-govern — the govern step

Read `shared/reference.md` §3, §5, §6, §8.1–5 and the plan's `audiences` (their `reads`) and `hidden`. Write
**`scripts/04-govern.sh`** with the three gates in this order, run it, `all checks passed`.

**MCP-first:** templates (`create_permission_template`), assignments (`assign_table_permission`) and table
governance (`set_table_lock_mask`) have MCP tools — use them through the builder's session. Row rules: probe
the tool list for a set-rls tool; if none, REST `PUT /project/table/rls` with a coverage row. Remember an MCP
write needs the direct verb open (§6): set locks in an order that keeps the builder working — assign
templates and rules **before** locking the verbs the builder channel needs, or lock last.

## Procedure
1. **Before any rule** (the teaching check): a non-admin role reads a served table → 200, ALL rows (`same`
   on the id list). A new object is open to any role's direct read until a template narrows it.
2. **Views**: write `db/views.sql` from the plan's `audiences[].reads` of kind `view` — each view carries the
   one column its rule binds (the viewer found through the join, the owner column, or a literal `WHERE` for
   open rows) and nothing an outsider must not see. Run as `logins.owner`; `GRANT SELECT` to `logins.api`
   (append to `db/roles.sql` or inline). Index each view per object (`table_type: "VIEW"` in the answer).
3. **Templates**: one per audience door-set from the plan, named plainly (`<role>-doors`), with roles ONLY in
   the verbs/channels the plan grants (everything else an empty string: nobody). One `none` template
   ("Nobody.") for objects served to no one.
4. **Assign** every catalogued object a template — served views to their audience template, raw tables
   (the auto-catalogued hidden ones included, §8.6) to the staff/none template per plan. **No object stays
   bare.**
5. **Table governance**: lock everything except exactly the open verbs (usually: direct read open on served
   objects; machine channel fully locked; agent channel locked in this project). Use the lock helper pattern
   (four verbs × three channels, explicit booleans).
6. **Row rules** where the plan's `reads[].rule` names a column:
   - First the two refusals, as checks: a rule on a relation column (`<table>.<col>`) → **400**
     (`cannot be used as a scope column`); a rule with `rls_header_key: X-Org-Id` → **400**
     (`already has a meaning on every request`).
   - Then the real rules: `{table: <object>, rls_column_name: <rule column>, rls_header_key: "X-User-Id"}`
     → 200 each.
7. **Checks, the heart of the step**:
   - **Each audience's visible row ids match the plan exactly**: for every seeded user of every audience,
     read each of their objects (`fc=id&oy=id.as`) and `same` the id list against what `db/seed.sql` and the
     plan's `reads[].via` say that user sees. Two users of the same role must see different rows where the
     rule differs.
   - Cross-door refusals: each audience reading another audience's object → **403**.
   - Hidden tables still hidden: **403** "locked for read for every caller" (auto-catalogued fully locked,
     §8.6 — only a nonexistent name answers 412).
   - **A raw header is whatever the caller says; a token decides**: read a scoped view with raw headers as
     user A → A's rows; create user B's token (read-only), read with B's token AND a spoofed
     `X-User-Id: A` → **B's rows** (`same` id lists). Store the token in `.state/`.
   - A verb open with no role listed is still refused (open one verb on one object whose template names
     nobody for it → 403 → close it again).

## Output
`db/views.sql`, updated grants, `scripts/04-govern.sh` (ran clean), rules live, coverage rows for every
templates/locks/rls call (tool or fallback).
