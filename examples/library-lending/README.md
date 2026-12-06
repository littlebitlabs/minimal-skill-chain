# A library-lending backend on Minimal, built by the skill chain

> **Worked example and the chain's first per-upgrade regression.** This folder is the unedited output of the
> chain's second full run (2026-12-06, Minimal Core **0.69.2**, minimal-setup 0.3.0, Relay 0.2.4): the
> backend the ten skills built from one problem statement, with every check recorded in
> [VERIFICATION.md](VERIFICATION.md) — 30 claims, all PASS, from a clean slate. The skills live at the
> repository root (`.claude/skills/`), not inside this folder. To build your own backend, start from the
> root README.

The problem statement: *members borrow copies and no copy is lent twice at once; librarians see only their
own branch; members see their own loans; an AI reminder agent reads overdue loans and records one reminder
per loan, and can do nothing else.* The chain turned it into `backend-plan.yaml`, then `db/`, `definitions/`,
`scripts/` (one check script per chapter, the race harness and its negative controls, a reset) and `docs/`
(command record, full transcript, MCP-coverage table — the builder works MCP-first).

## Why this run exists twice over

It is also the regression against the first run ([../event-tickets/](../event-tickets/), Core 0.62.13):
every behaviour that moved between the releases was found by a failing check here, fixed forward, and
recorded in [docs/latest-minimal-notes.md](docs/latest-minimal-notes.md). The headlines — tables are now
auto-catalogued fully locked (a hidden table answers 403, not 412); MCP sessions are standing; token user ids
need no `mcp:` prefix; `key_type` gates each MCP tool's semantic verb and a token may not mint a broader one,
which closes the 0.62.13 "agent loosens its own rules" finding at the Minimal layer (the database login is
re-proven as the final line anyway).

## Re-run it

You need Docker with Compose v2, `python3`, `openssl`, `curl`, a Minimal license, and a Minimal stack set up
per the root README (this run used its own compose project `mskc-core` on ports 15045/15046). The scripts
anchor on this folder: with the `minimal-setup/` clone at the repository root, point them at it first.

```bash
export MINIMAL_PORT=15045 MCP_PORT=15046 STACK=mskc-core
export COMPOSE_DIR=$PWD/../../minimal-setup/compose
scripts/99-reset.sh --yes && scripts/run-all.sh   # 02-model ... 09-go-live, clean slate, stop on first FAIL
scripts/08-verify.sh                              # the read-only re-run; "all checks passed" is the done gate
```

The scripts read the server key from the stack's `config/minimal.yml` and never print it; passwords and
tokens go to `.state/` (git-ignored). The sample data in `db/seed.sql` is synthetic.
