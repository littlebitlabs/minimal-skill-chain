# An event-tickets backend on Minimal, built by a skill chain

> **Worked example.** This folder is the unedited output of the chain's first full run (2026-11-19, Minimal
> Core 0.62.13): the backend the ten skills built from one problem statement, with every check recorded in
> [VERIFICATION.md](VERIFICATION.md). In this copy the skills live at the repository root (`.claude/skills/`),
> not inside this folder. To build your own backend, start from the root README.
>
> **Do not copy the agent's role lists on a newer Minimal.** 0.62.13 needed the agent in the project's write
> list. From 0.69.2 the read list is enough, and write lets the agent read its action's database password.
> See [../library-lending/](../library-lending/).

Two things live here, on purpose in one repository:

1. **The skill chain** (`.claude/skills/`): ten Claude skills — plan, model, serve, govern, logic, agent, go-live,
   verify, reset, and an orchestrator — that carry the procedure the Minimal crash-course repos follow
   (model → serve → govern → logic → agents → go live). The skills carry the *procedure*; one file,
   `backend-plan.yaml`, carries the *content*. Point the chain at a problem statement and it builds a
   live-verified backend on a Minimal instance, writing the same artifacts a hand-built repo has: one check
   script per chapter, a command record, `VERIFICATION.md`.
2. **The event-tickets backend** those skills built (`db/`, `definitions/`, `scripts/`, `docs/`): fans buy seats
   and none is sold twice; gate staff see only their own event; an AI refund agent is held by its database
   login, not by rules it can rewrite.

The builder works **MCP-first**: every operation that has an MCP tool is done over MCP, and every operation
that has none (or is refused) falls back to REST and is recorded. The coverage table in
`docs/mcp-coverage.md` is a deliverable of its own.

## Run the chain

You need Docker with Compose v2, `python3`, `openssl`, `curl`, a Minimal license, and Claude Code opened in
this repository.

1. Invoke the **minimal-orchestrator** skill with a problem statement (or run each skill in order, starting
   with **minimal-plan**).
2. The plan skill writes `backend-plan.yaml` and stops. **A human reads it and says go.** Nothing is created
   before that.
3. The chain then builds and checks each step on the live stack, stopping on the first FAIL.

Every check script prints one `ok` or `FAIL` line per check and exits non-zero on any FAIL:

```bash
export MINIMAL_PORT=14945 MCP_PORT=14946 STACK=tixc-core
scripts/run-all.sh          # 02-model ... 09-go-live, after the stack is up (docs/commands.md, part 1)
scripts/99-reset.sh --yes   # start over: deletes only this plan's org, database, logins and local state
```

## License and name

The repository name and the license are placeholders until they are decided. The sample data in `db/seed.sql`
is synthetic. The scripts read the server key from `minimal-setup/compose/config/minimal.yml` and never print
it; passwords and tokens go to `.state/` (git-ignored).
