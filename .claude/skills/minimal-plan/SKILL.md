---
name: minimal-plan
description: Turn a problem statement into backend-plan.yaml, the contract every other chain skill reads. Makes no live calls. Ends at the human pause - nothing is created until a person reads the plan and says go.
---

# minimal-plan — the problem statement becomes the plan file

Read `.claude/skills/shared/reference.md` first, especially **§8 Hard limits**: the plan must be buildable
within them, because the later skills refuse to work around them.

## Inputs
A problem statement (one line to a paragraph): what the backend is for and who uses it.

## Procedure
1. Name the audiences (roles) and, for each, what they may read and do. Apply the limits:
   - A read scoped to "their own rows" by a column the object itself carries → a plain row rule on that
     column bound to `X-User-Id`.
   - A read scoped through a relation (staff of an event, members of a company, assignee of a ticket) → a
     **view** that joins the membership/assignment table and carries one `viewer`-like column; the rule binds
     that column. A rule cannot follow a relation, a literal, a date, or `X-Org-Id` (§8.1–4).
   - A read of "the open/public rows" → a view with the literal in its `WHERE`, no rule.
   - Anything nobody outside should see → `hidden`: never indexed, never granted to the serving login.
2. Name the writes. Every write that is "more than a row" (several tables, a claim, a computed value) is an
   **action**: one YAML definition, all-or-nothing, identity from `input["X-User-Id"]`, claim-first. For each
   action with a "exactly one wins" story, plan the race (callers, rounds) AND its negative control.
3. Plan the agent (if the problem has one): its one job, its own project, its narrow database login(s), the
   triggers (keyed on `session_user`, pinned `search_path`) and unique indexes that hold it, and the one
   governed action exposed over MCP to its role. Its definitions' `permission` lists only the builder: no
   human door in a project the agent can write (§8.9).
4. Decide names: org id + abbreviation (**≤5 chars**), project ids/abbreviations, database, space, postgres
   logins, user ids per audience. Short, plain, lowercase.
5. Write **`backend-plan.yaml`** at the repo root, in this shape (sections the step skills read by name):

```yaml
concept: <one line>                     # the problem statement
org:     {id: ..., name: ..., abbreviation: ...}      # abbreviation 5 chars at most
project: {id: ..., name: ..., abbreviation: ..., database: ...}
agent_project: {id: ..., name: ..., abbreviation: ...}
space: dev
stack: {compose_project: ..., minimal_port: ..., mcp_port: ...}
logins:                                  # postgres roles; passwords are made at run time, into .state/
  owner: ...                             # owns the database and runs the DDL
  api: ...                               # the project registers this; it reads ONLY what is served
  app: ...                               # the app's definitions run with this
  agent_read: ...                        # the agent project registers this: reads the agent views only
  agent_act: ...                         # the agent's one action runs with this; triggers bound it
audiences:
  - role: ...
    users: [...]                         # seeded people, by X-User-Id
    reads:
      - {object: ..., kind: view|table, rule: <column>|null, via: <one line: what the view joins/filters>}
tables:  [...]                           # db/schema.sql + db/seed.sql, plain SQL
hidden:  [...]                           # never indexed, never granted to the api login
actions:
  - name: ...                            # one definition each
    uri: <feature/verb>
    caller: <role>
    runs_with: <login>
    steps: [<one line per step: who, claim, check, write...>]
    race: {callers: N, rounds: N, negative_control: true|false}
    guards: [<CHECKs, unique indexes the database keeps>]
agent:
  job: <one line>
  role: ...
  user_id: <...>                         # plain id; the old mcp: prefix still works but is not needed
  views: [...]                           # what agent_read may see
  action: <name from actions>            # the one governed action, mcp-exposed to the role
  triggers: [<one line each: what the database refuses>]
  unique: [<one line each>]
builder:                                 # the chain's own door, MCP-first
  role: builder
  tokens: [<one per project>]            # deleted at go-live
pause_after_plan: true
```

6. Sanity-check the plan against §8 point by point; write the result as a comment block at the top of the
   file (`# limits check: ...` one line per limit that applies).

## Check (the human pause)
This skill's check is a person. Stop after writing the file. Show where it is and ask for approval.
**Create nothing live — no clone, no container, no org — until the answer is go.**
