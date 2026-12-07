# Minimal skill chain — spec

Draft for owner review, 2026-11-19. Nothing is built.

**Idea:** the three earlier hand-built concept repos each build a backend on a live Minimal in the same steps — model, serve, govern, logic, agents, go live — and only the content changes: one script per chapter, about 45 operations of plain SQL and REST (MCP only in the agents step), each printing `ok` or `FAIL` and exiting non-zero. Package each step as a Claude skill and chain them, so a problem statement ("a clinic booking backend") becomes a live-verified backend. The skills carry the procedure; a plan file carries the content.

## Pieces

- Seven step skills — **plan, model, serve, govern, logic, agent, go-live** — plus **verify**, **reset**, and an **orchestrator** that runs them in order and stops on the first FAIL.
- One contract: **`backend-plan.yaml`** (appendix). The plan skill writes it; every other skill reads it.
- One pause: after plan, before anything is created, a human reads the plan file and says go.
- Ids, passwords and tokens go to a git-ignored `.state/` folder, never printed; the command record masks them.

## The skills

Each skill is instructions plus a check script that fails loudly; inputs are the plan file and `.state/`.

- **plan** — problem statement → `backend-plan.yaml`, applying the limits the later steps must respect (what a row rule can key on, what needs a view, what an agent must not hold). No live calls. Check: the human pause.
- **model** — database role and database; org, project (registers the database), space; schema and seed SQL; index the project. Checks: the first table serves; an altered table answers 417 until re-indexed.
- **serve** — read as each audience through the Auto API (every indexed table is already an endpoint): paging, columns, order, filters, formats; a token in place of the five identity headers. Checks: no paging 406; writes refused (fresh table 403, read-only token 401).
- **govern** — per object: a permission template (a role list per verb per channel), table governance (which verbs are open at all), a row rule where the plan says; scopes a rule cannot carry become views with rule `viewer_id = X-User-Id`; internal tables hidden (412). Checks: each audience's visible row ids match the plan exactly; a rule on `X-Org-Id` is refused; a spoofed `X-User-Id` loses to a token; closed verbs answer 403.
- **logic** — CHECK constraints; a narrow database login for definitions; YAML definitions: ordered SQL/Lua steps that succeed or fail together, identity from `input["X-User-Id"]`, claim-first updates. Checks: bad input is 424 and writes nothing; a failing later step rolls earlier writes back; the body cannot override identity or computed values; the race harness (simultaneous callers, exactly one winner per round, the loser 424) with its negative control; the login is refused outside its grants.
- **agent** — built from the two hand builds whose `06-agents.sh` goes furthest, not the one that stops at putting the agent's role in the project's lists. The agent gets a project of its own, and its database login is the boundary: views of one tenant, triggers keyed on `session_user` with a pinned `search_path`, unique indexes; one governed action, a definition exposed over MCP to the agent's role — no human door in that project. The builder's powers never reach the runtime agent. Checks: reads bounded to the tenant; close and delete refused; the attack — the agent opens its own locks and templates, and Postgres still refuses; every call, refused ones included, on the audit record with the session id.
- **go-live** — sweep the live system, not intentions. Checks: no table without a template; row scopes present; every token narrow and expiring; the audit trail holds the expected calls.
- **verify** — re-runs every check without creating anything and writes `VERIFICATION.md` (claim, command, result, PASS or FAIL, a "Cannot / not as expected" section); also the per-upgrade regression run.
- **reset** — delete the plan's org, drop its database and roles, restart Minimal (it keeps row scopes in memory), clear `.state/`. Touches only the plan's names.
- **orchestrator** — plan → pause → model → … → go-live → verify; stops on any FAIL; writes the command record as it goes; resumable at a step.

## What carries the value

- **govern:** tenancy through views. A row rule binds one column of one object to one header; `X-Org-Id` is refused; a header of your own is forgeable and passes Pitstop's gateway — so the tenant is found through the person. One rule per object; composite foreign keys refuse cross-tenant rows.
- **logic:** all-or-nothing definitions, claim-first updates, and a race harness whose negative control (guard off, double wins) proves the harness can fail.
- **agent hardening:** an MCP agent must hold the project write role, and that role can change the project's governance over MCP — so the boundary is the database login, triggers and indexes, never Minimal's own rules.
  Correction 2026-12-07: on 0.69.2 the read role is enough; a task agent never gets the write role.

## Risks

- A skill is instructions, not a guarantee → every check is a script with `ok`/`FAIL` lines and a non-zero exit.
- Pinned to Minimal 0.62.13 → the repos' VERIFICATION rows become the per-upgrade regression test.
- Passing checks prove the setup does what it says, not that the governance fits the business → the human pause.
- Secrets only in `.state/` and `.env.local`; no transcript or commit carries one.

## Test plan

- Run one fresh concept through the chain and compare with a hand-built repo: scripts, `VERIFICATION.md`, command record, audit trail.
- Group 1 (three earlier concepts) is hand-built right now; the test is **event tickets** (group 2): chain-build it, then diff against its hand build.

## Decisions (owner, 2026-11-19)

- The skills live in the concept repo (`.claude/skills/`): each concept repo carries its own copy of the chain and stays self-contained.
- The builder works over MCP, on purpose: the chain doubles as a probe of whether every operation can be done without REST. Where no MCP tool exists or a call is refused (known on 0.62.13: creating the org takes the server key over REST; the audit read is refused over MCP), the skill falls back to REST and records the gap — that list is part of the hand-over.
- Which model runs the chain is the user's choice; the skills assume Claude Code, not a particular model.
- "Done" hands over the complete working feature on top of Minimal: the live backend passing verify, with the repo as its record.
- The chain test is approved.

## Appendix: `backend-plan.yaml` sketch

```yaml
concept: event tickets                  # the problem statement, one line
org:     {id: tix, abbreviation: tix}   # abbreviation: 5 characters at most
project: {id: box, database: tickets}
audiences:                              # one entry per role
  - role: fan
    reads: {orders: {rule: fan_id}}     # a plain row rule on X-User-Id
  - role: gate
    reads: {gate_scans: {view: staff joined to events, rule: viewer_id}}   # the rule must follow a relation -> a view
  - role: organiser
    reads: {organiser_sales: {view: sales joined to events to staff, rule: viewer_id}}
tables:  [events, seats, orders, payments]   # db/schema.sql + db/seed.sql
hidden:  [internal_notes]
actions:                                # one YAML definition each, all-or-nothing
  - name: orders/buy
    caller: fan
    steps: [claim the seat (UPDATE ... WHERE state = 'open'), create the order, hold the payment]
    race:  {callers: 2, rounds: 10, negative_control: true}   # exactly one winner; prove the harness can fail
agent:
  job:    refunds up to a cap, one per ticket
  bounds: {project: tix-agent, login_sees: [three refund views],
           triggers: [cap, claim-first], unique: one refund per ticket}
pause_after_plan: true                  # a human reads this file before anything is created
```
