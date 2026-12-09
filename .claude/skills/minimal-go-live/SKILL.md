---
name: minimal-go-live
description: Chain step 7 - sweep the live system, not intentions, in every project. No object without a template, row scopes present, every token narrow and expiring, the builder's own tokens deleted, the audit trail holding the expected calls.
---

# minimal-go-live — the go-live step

Read `shared/reference.md` §3, §6 and the whole plan. Write **`scripts/09-go-live.sh`**, run it,
`all checks passed`. Everything here reads the LIVE system; nothing is configured from memory.

## Procedure
1. **Governance sweep, both projects**: `GET /project/table/permission/all?ps=50&pg=0` (probe an MCP list
   tool; else REST, coverage row). Print the table (object, template, locked ops per channel). The catalog
   holds EVERY table (auto-catalogued, §8.6) plus the indexed views: FAIL if any object has no template or
   the count differs from the plan's tables+views (if governance drifted, fix it, don't shrug).
2. **Row scopes present**: for every plan read with a `rule`, `GET /project/table/rls` → the rule's column
   (`has rls_column_name`).
3. **Hidden still hidden**: each `hidden` table → **403** "locked for read for every caller" at lock_mask
   4095 (only a nonexistent name answers 412).
4. **The builder leaves no standing door**: delete/revoke the builder's MCP tokens (probe a revoke/delete
   token tool over MCP — using the builder's own session last; else REST; coverage row). A deleted token must
   then fail a fresh MCP call (`expect` the refusal).
5. **Tokens sweep, both projects**: `GET /access/token/all` — print name, owner, roles, key_type, expires.
   FAIL if any live token has no expiry, holds `admin` or `builder`, or is broader than its job
   (the audience tokens read-only, the agent token `cr--` — read and act, §2).
6. **The audit trail holds the run**: REST `GET /audit/logs` (refused over MCP), rows since
   `.state/run_started`, read in ONE large page (§3: paging the trail can skip rows): the model/serve/govern
   milestones, the definitions' calls (201s and 424s), the agent's session (its refusals and tampering
   included). `same` on an expected-set check like the agent step's, but spanning the run.

## Output
`scripts/09-go-live.sh` (ran clean), builder tokens gone, coverage rows for the sweep calls.
