---
name: minimal-verify
description: Chain step 8 and the per-upgrade regression - re-run every check that creates nothing and write VERIFICATION.md (claim, command, result, PASS or FAIL, plus a Cannot / not as expected section). The chain is done only when this passes on the live stack.
---

# minimal-verify — the verify step

Read the whole plan and every step script. Two jobs: the re-run, and the record.

## 1. The re-run (`scripts/08-verify.sh`)
Re-run every check that **creates nothing**, against the live stack, each as one `ok`/`FAIL` line:
- serve: the seeded reads, 406 without paging, formats, token read, token-write 401;
- govern: every audience's visible id lists (as they stand NOW — the logic/agent steps changed rows: compute
  the expected lists from `sqlq`, not from the seed), cross-door 403s, the hidden-table locked-403s, the
  spoofed-header-vs-token
  pair, the two refused rules (400s);
- logic: the wrong-role 403, a bad-input 424 (it writes nothing, so it is re-runnable), the app login's
  `permission denied` pair;
- agent: agent_read/agent_act straight-to-Postgres refusals; the agent token's view reads and raw-table
  refusal (a fresh session is fine - it only records);
- go-live: the governance sweep, rls presence, hidden, token sweep, and that the builder's tokens stay dead.
What it must NOT do: register definitions, create orgs/projects/tokens (the agent session is the one
exception), run races, or write rows. The creating checks are evidenced by their committed outputs
(`docs/race*.out.txt`, the transcript) — point at them, don't repeat them.

## 2. The record (`VERIFICATION.md`)
One table row per claim across ALL steps, five columns with `#` first: **# | Claim | Command | Result |
PASS/FAIL**. The map reads exactly this shape: a `|` inside a cell drops the row, and a card turns green only
when a claim names the object or action by its exact name. Write it from what
actually ran (the transcript), not from intentions. Then two sections:
- **Cannot / not as expected** — everything Minimal refused or did differently than a reader would expect,
  with the real answer (the 400 on relation rules and X-Org-Id, the MCP refusals, the agent's powers, every
  REST fallback with its reason — mirror `docs/mcp-coverage.md`).
- **How to re-run** — the three commands (stack up, `scripts/run-all.sh` from reset, `scripts/08-verify.sh`).
Secrets stay masked everywhere.

## 3. The hand-off collections
`python3 .claude/skills/shared/export-collections.py` writes `docs/collections/` from the plan and the
definitions: the four formats minimal-pitstop ships per dataset — Postman v2.1, Bruno (native folder),
Insomnia (v4 export) and OpenAPI 3.0 — with an environment for the first three (Postman's own file,
Bruno's `environments/local.bru`, a resource inside the Insomnia export). Credential-free by design: every
token variable is EMPTY (mint one with the collection's own request, or fill it locally from `.state/`).
Prove them before handing over: every generated path must appear in `docs/transcript.md` (the stack's
health requests, recorded in the pre-flight, may be in `docs/commands.md` instead), and the read requests
must answer 200 on the live stack with a `.state/` token. Never commit a filled environment.

## 4. The backend map
`python3 .claude/skills/shared/export-map.py` writes `docs/map.html` from the plan and the finished
VERIFICATION.md: one self-contained page (inline JS/SVG, no CDN, renders from `file://`) that draws the
backend as a node canvas — audiences and the agent on the left, the org/project hub in the center, served
objects and actions on the right with a green dot where every claim mentioning the card is PASS, the
agent's path through an MCP channel node, and the claims in a searchable panel filterable by audience.
Run it AFTER VERIFICATION.md is final: the dots read the claims table. Open the page once in a browser:
every dot green, and the pass pill equal to the table's PASS count.

## Per-upgrade regression
On a new Minimal version: fresh stack, `scripts/99-reset.sh --yes`, `scripts/run-all.sh`,
`scripts/08-verify.sh`. Every row of VERIFICATION.md that changes behaviour is a finding.

## Output
`scripts/08-verify.sh` (ran clean), `VERIFICATION.md`, `docs/collections/` (the three files),
`docs/map.html`. The chain's
"done": this skill's run ends `all checks passed` on the live stack.
