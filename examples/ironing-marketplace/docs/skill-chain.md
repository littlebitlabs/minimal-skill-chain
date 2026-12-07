# The skill chain: how one paragraph became this backend

## What a skill is

- A skill is a folder with a `SKILL.md`: **written instructions** that Claude Code follows. It is not a program.
- Claude reads the instructions, writes the SQL, YAML and scripts **for your problem**, runs them and checks them.
- Every step must end `all checks passed`. One `FAIL` stops the chain.
- The ten skills are in [.claude/skills/](../../../.claude/skills/), with shared helpers in `shared/`.

## How you use it

1. Have Docker, `python3`, `curl`, `openssl` and a Minimal licence.
2. Open Claude Code in this repository.
3. Type `/minimal-orchestrator` and describe your problem in a paragraph.
4. Read the plan it writes. Ask for changes, or say **go**.
5. The chain builds, checking as it goes.

## The chain

```
                 minimal-orchestrator runs all of this
plan -> YOUR GO -> pre-flight -> model -> serve -> govern -> logic -> agent -> go-live -> verify
                                                                      minimal-reset: start over
```

## Each skill

### 1. `minimal-orchestrator` - runs the others

- **Does:** runs the steps in order, pauses for you, stops on the first failure, can resume at any step.
- **Writes:** [scripts/run-all.sh](../scripts/run-all.sh), [commands.md](commands.md) (how the stack was made).
- **Here:** started a separate stack on its own ports, without touching others on the machine.

### 2. `minimal-plan` - paragraph to plan

- **Does:** decides who may see what, which writes are all-or-nothing, and what holds the AI agent.
- **Writes:** one file, [backend-plan.yaml](../backend-plan.yaml). Every later skill reads it.
- **Checks:** the plan against the platform's hard limits. Nothing live is created.
- **Then you:** this plan changed three times before the go: everything tunable became data, each provider
  got their own price, and locations are rounded to about 1 km.

### 3. `minimal-model` - the database

- **Does:** database, logins, organization, project. Tables in plain SQL. Tells Minimal which ones to serve.
- **Writes:** [db/schema.sql](../db/schema.sql), [db/seed.sql](../db/seed.sql), [db/roles.sql](../db/roles.sql),
  [scripts/02-model.sh](../scripts/02-model.sh).
- **Proved:** orders, payments and reminders answer 403 (locked); a changed table needs re-indexing.

### 4. `minimal-serve` - the APIs appear

- **Does:** reads each served table as an API. No code is written for this.
- **Writes:** [scripts/03-serve.sh](../scripts/03-serve.sh).
- **Proved:** paging is required; CSV, JSON, XML and YAML; a read-only token cannot write.

### 5. `minimal-govern` - who may see what

- **Does:** one view and one rule per audience. A permission template says which role may do what.
- **Writes:** [db/views.sql](../db/views.sql), [scripts/04-govern.sh](../scripts/04-govern.sh).
- **Proved:** the same request returns different rows to different people (`cara` sees orders 1 and 5,
  `carl` sees 4 and 6). A token beats a faked user header.

### 6. `minimal-logic` - the writes

- **Does:** every write that matters is a YAML file of ordered steps: all happen, or none.
- **Writes:** [definitions/](../definitions/), [db/guards.sql](../db/guards.sql),
  [scripts/05-logic.sh](../scripts/05-logic.sh), [scripts/race.py](../scripts/race.py).
- **Proved:** five providers accept at once and one wins, 10 of 10 rounds. With the guards off, every round
  has two winners, so the test is real.

### 7. `minimal-agent` - the AI, boxed in

- **Does:** gives the agent its own project, a narrow database login and one action over MCP.
- **Writes:** [db/agent.sql](../db/agent.sql), [reminders-record.yaml](../definitions/reminders-record.yaml),
  [scripts/06-agents.sh](../scripts/06-agents.sh).
- **Proved:** it cannot widen its own key; with the rule removed from its action, the database still refuses.

### 8. `minimal-go-live` - sweep the live system

- **Does:** checks what is really there, not what was intended.
- **Writes:** [scripts/09-go-live.sh](../scripts/09-go-live.sh).
- **Proved:** every object has a template, the builder's tokens are deleted, the audit trail has the agent's calls.

### 9. `minimal-verify` - the proof and the hand-off

- **Does:** re-runs every check that changes nothing, then writes the record.
- **Writes:** [scripts/08-verify.sh](../scripts/08-verify.sh), [VERIFICATION.md](../VERIFICATION.md),
  [collections/](collections/) (Postman, Bruno, Insomnia, OpenAPI), [map.html](map.html).
- **Proved:** 36 claims, all passing.

### 10. `minimal-reset` - start over

- **Does:** deletes only this plan's organization, database and logins. Not part of the normal run.
- **Writes:** [scripts/99-reset.sh](../scripts/99-reset.sh). It refuses to run without `--yes`.

## What the chain did not do

- **Sign-in.** The backend trusts the identity headers. Production needs an identity provider and a gateway in
  front ("Going to production" in the repository README).
- **The web app.** It was written afterwards, on the APIs the chain made.
- **Untested items** are listed in [VERIFICATION.md](../VERIFICATION.md).
