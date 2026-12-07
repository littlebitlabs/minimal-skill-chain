---
description: Build a verified backend on Minimal with the ten-skill chain in this repository (plan → model → serve → govern → logic → agent → go-live → verify). Use when asked to build a backend on Minimal from a problem statement, to re-run or resume the chain, or to regression-test it on a new Minimal release.
---
<!-- generated from minimal-chain-SKILL.md v0.6.4 by scripts/render-agent-skills.sh — do not edit by hand -->


# The Minimal skill chain — run it with your agent

<!-- AMEND ONLY. The canonical adapter: every file in agent-skills/ is rendered from this one by
     scripts/render-agent-skills.sh. This file points INTO the repository's skills on purpose — the
     skills are the single source of the procedure; this adapter only tells your agent where they
     live and which rules are not optional. -->

The chain is ten Markdown skills at `.claude/skills/` in this repository — plain procedure plus
bash/REST/MCP, written as Claude Code skills but followable by any coding agent that can read files
and run shell commands. One file, `backend-plan.yaml`, carries the content; the skills carry the
procedure; every claim the built backend makes is checked against the live stack and recorded.

## Before you start

You need Docker with Compose v2, `python3`, `openssl`, `curl`, and a Minimal licence (two files from
the owner — never print or commit them). Work in a clone of THIS repository: the chain clones the
`minimal-setup` stack into it (git-ignored) and writes its artifacts at the repository root
(`backend-plan.yaml`, `db/`, `definitions/`, `scripts/`, `docs/`, `VERIFICATION.md`).

## The procedure

1. Read `.claude/skills/shared/reference.md` WHOLE — the ground truth, live-verified on Minimal
   Core 0.69.2. Nothing below makes sense without it.
2. Follow `.claude/skills/minimal-orchestrator/SKILL.md`. The order is
   **plan → PAUSE → pre-flight → model → serve → govern → logic → agent → go-live → verify**;
   each step is `.claude/skills/minimal-<step>/SKILL.md`, and `minimal-reset` is the way back to a
   clean slate (never part of the chain itself).
3. Give the plan skill one problem statement, a line to a paragraph: what the backend is for, who
   uses it, and the invariants that must hold.

## Rules that are not optional

- **The human pause.** After `backend-plan.yaml` is written, STOP and show it. Nothing live — no
  clone, no container, no org — before a person reads the plan and says go.
- **Stop on the first FAIL.** A step ends `all checks passed` or the chain stops there. Fix the
  step, re-run THAT step, then continue. Never mark a step done with a FAIL in its output.
- **MCP-first.** Every builder operation that has an MCP tool goes over MCP; each operation appends
  one row to `docs/mcp-coverage.md`, and a REST fallback records the refusal's real answer.
- **The record is written as you go, never reconstructed**: `docs/commands.md` (the pre-flight),
  `docs/transcript.md` (every step's commands and answers, written by `scripts/run-all.sh`), and
  `VERIFICATION.md` at the end (the verify skill's per-claim table).
- **Secrets.** Ids, passwords and tokens live only in the git-ignored `.state/`; every record masks
  them; grep `git log -p` for every secret value before calling the work done.
- **Stack discipline.** The stack gets its own compose project name (`-p $STACK` on every call) and
  its own ports; look before binding (`docker compose ls -a`, `lsof`); never touch another stack,
  volume or compose project; never prune.

## What done looks like

The verify step's script ends `all checks passed` on the live stack, and the repository holds the
plan, `db/`, `definitions/`, `scripts/`, `docs/` (including `docs/collections/`: the built surface in
Postman, Bruno, Insomnia and OpenAPI form with environments, credential-free) and `VERIFICATION.md`. Two complete runs show the
shape: `examples/event-tickets/` (Core 0.62.13, 28 claims) and `examples/library-lending/`
(Core 0.69.2, 30 claims, plus the divergence notes a version upgrade produced).

## If your agent loses the thread

Every step script the chain writes is re-runnable against the live stack, and `.state/` carries the
ids and secrets between steps: re-run the last step's script and continue. To start over,
`scripts/99-reset.sh --yes` deletes only the plan's org, database, logins and local state — then
`scripts/run-all.sh` runs the whole chain from the clean slate.
