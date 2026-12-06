---
name: minimal-orchestrator
description: Run the Minimal chain end to end - plan, the human pause, then model, serve, govern, logic, agent, go-live, verify - stopping on the first FAIL, writing the command record as it goes, resumable at any step. Start here for "build me a backend on Minimal".
---

# minimal-orchestrator — the chain

Read `shared/reference.md` once, whole. The chain is: **plan → PAUSE → pre-flight → model → serve → govern →
logic → agent → go-live → verify**. Each step is its own skill (`minimal-<step>`): follow it exactly, in
order. The reset skill is not part of the chain; it is the way back to a clean slate.

## Rules
- **Stop on the first FAIL.** A step ends `all checks passed` or the chain stops there. Fix the step (the
  script, the SQL, the definition — or the skill itself if the procedure was wrong), re-run THAT step, then
  continue. Never mark a step done with a FAIL in its output.
- **The pause is not optional.** After minimal-plan writes `backend-plan.yaml`, show it and wait for a
  human go. Nothing live exists before the go: no clone, no container, no org.
- **Resumable**: each step's scripts are re-runnable against the live stack; `.state/` carries ids and
  secrets between steps. To resume, re-run the last step's script and continue. To start over:
  `scripts/99-reset.sh --yes` then `scripts/run-all.sh` (write it: 02 → 03 → 04 → 05 → 06 → 09 in order,
  TRANSCRIPT to `docs/transcript.md`, stop on first failure — then 08-verify).
- **The record is written as you go**, never reconstructed: `docs/commands.md` part 1 is the pre-flight
  (look-around, clone, setup, up, health — every command with its real, trimmed output); the step scripts
  write the transcript themselves; `docs/mcp-coverage.md` gets a row per operation (MCP-first, §6).
- **Secrets**: only ever in `.state/` and the stack's own gitignored files; masked in every record; check
  `git log -p | grep` for every secret name before calling the work done.

## Pre-flight (after the go, before model)
1. Look before binding: `docker compose ls -a`, `docker ps`, `docker stats --no-stream`,
   `lsof -nP -iTCP -sTCP:LISTEN` on the plan's ports. The plan's stack name and ports must be free; another
   stack's names, containers and volumes are not yours to touch.
2. Memory discipline: this machine may run several stacks. Start yours only when the Docker VM has room
   (the Core stack is 3 containers; check `docker stats --no-stream` first; if a container is OOM-killed —
   exit 137 — check memory before retrying).
3. Fresh clone of `minimal-setup` INTO this repo (git-ignored), `setup.sh` with the plan's ports and the
   owner's licence files (never printed, never committed), `COMPOSE_PROJECT_NAME=$STACK` into `compose/.env`,
   `fetch-binaries.sh`, `up -d --build` with `-p $STACK`, then the three health checks (reference §1).
4. When the chain is done and captured: `docker compose -p $STACK stop` (keep volumes).

## Done means
verify ended `all checks passed` on the live stack — the complete working feature on top of Minimal — and
the repo holds the skills, the plan, `db/`, `definitions/`, `scripts/`, `docs/commands.md`,
`docs/transcript.md`, `docs/mcp-coverage.md` and `VERIFICATION.md`, committed on a branch, no secret in
history.
