# Minimal skill chain

Ten [Claude Code](https://claude.com/claude-code) skills that turn a one-paragraph problem statement into a
**live, verified backend** on [Minimal](https://littlebitlabs.com): schema and seed data, every table served as a
REST endpoint, role-and-row governance, transactional custom APIs, an isolated project for an AI agent, tokens,
and an audit sweep — each step proven by a check script that prints `ok` or `FAIL` and exits non-zero on any FAIL.

The skills carry the *procedure*; one file, `backend-plan.yaml`, carries the *content*. Change the plan and the
same chain builds a different backend.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/what-you-get.svg">
  <img alt="What you bring, what the chain runs, what you get" src="docs/img/what-you-get-light.svg">
</picture>

```
problem statement
      │
   minimal-plan ──► backend-plan.yaml ──► HUMAN PAUSE (you read it and say go)
      │
   minimal-model    database, org, project, space, schema, seed, index
   minimal-serve    every indexed table answers through the Auto API
   minimal-govern   roles, templates, row rules, scoped views, hidden tables
   minimal-logic    all-or-nothing custom APIs, claim-first writes, race harness
   minimal-agent    an isolated project + narrow DB login for an AI agent
   minimal-go-live  sweep the live system: no open doors, narrow tokens
   minimal-verify   re-run every check read-only, write VERIFICATION.md
      │
   minimal-reset    start over: deletes only this plan's org, database, logins
   minimal-orchestrator  runs the above in order, stops on the first FAIL
```

## Input

One problem statement, a line to a paragraph: what the backend is for, who uses it, and the invariants.
For example:

> An event-tickets backend. Fans buy seats and none is sold twice. Gate staff scan tickets and see only
> their own event. Organisers see their own sales. An AI care agent refunds up to a cap, one refund per
> ticket, and cannot do anything else.

That exact statement produced [`examples/event-tickets/`](examples/event-tickets/) — 28 verified claims,
including a race test (simultaneous buyers, exactly one wins) and its negative control (guard off, the seat
sells twice, proving the harness can fail). A second statement (library lending, with an AI reminder agent)
produced [`examples/library-lending/`](examples/library-lending/) on the latest Minimal — 30 claims.

## Use it

The chain assumes Claude Code (any model); the skills are Markdown plus plain bash/REST/MCP, so other coding
agents can follow them too — [`agent-skills/`](agent-skills/) carries a ready-made adapter in each agent's
native format (Cursor, Copilot, Codex, Windsurf, Cline, Aider, and more).

1. Copy `.claude/skills/` into your own (new or empty) repository. Each concept repo carries its own copy of
   the chain and stays self-contained.
2. You need Docker with Compose v2, `python3`, `openssl`, `curl`, a local Minimal stack
   ([minimal-setup](https://github.com/littlebitlabs/minimal-setup)) and a Minimal license.
3. Open Claude Code in your repository and invoke the **minimal-orchestrator** skill with your problem
   statement (or run each skill in order, starting with **minimal-plan**).
4. The plan skill writes `backend-plan.yaml` and stops. **Nothing is created until you read the plan and say
   go.** The chain then builds and checks every step on the live stack, stopping on the first FAIL, and hands
   you `VERIFICATION.md`, a command record, an MCP-coverage table, and `docs/collections/` — the built
   surface in the format of your API tool (Postman, Bruno, Insomnia or OpenAPI, with an environment for
   the first three), credential-free (token variables stay empty by design, the same rule as Pitstop's
   downloads).

The builder works **MCP-first**: every operation with an MCP tool runs over MCP; the few that have none
(creating the org, reading the audit trail) fall back to REST and are recorded. Ids, passwords and tokens go
to a git-ignored `.state/` folder and are never printed; the command record masks them.

## Using the built backend from agent frameworks

The chain's output is what runtime orchestrators consume. The `minimal-agent` step leaves an isolated agent
project with a narrow database login and one governed action over MCP:

- **Google ADK**: `McpToolset` (StreamableHTTP) with a static `LB-Access-Token` header — about ten lines, no
  shim. Human approval via `require_confirmation` works for governed writes.
- **Dify**: the native MCP client with the same token header loads every tool; enable a small tool subset per
  app (sending all tool schemas on every LLM call is ~14x the token cost of six).
- Governance holds server-side through any client: a model cannot exceed its token's role, and refusals come
  back as readable errors.

## Verified on

Minimal Core **0.69.2** (minimal-setup 0.3.0, Relay 0.2.4), 2026-12-06: the whole chain ended
`all checks passed`, 30/30 claims PASS. See [`examples/library-lending/VERIFICATION.md`](examples/library-lending/VERIFICATION.md).
First verified on Core **0.62.13** (2026-11-19, 28/28:
[`examples/event-tickets/VERIFICATION.md`](examples/event-tickets/VERIFICATION.md)). The per-claim table
doubles as the regression test for a Minimal upgrade — the 0.69.2 run IS that regression, and every
divergence it caught is in
[`examples/library-lending/docs/latest-minimal-notes.md`](examples/library-lending/docs/latest-minimal-notes.md).

## Going to production

The chain runs **Core-direct** on purpose: the engine trusts whatever `X-User-*` headers it is handed, so
in dev you can *be* anyone with one curl flag — which is exactly how the chain tests its own rules. The
right mental model for production is not "harden Core" but "identity is a separate layer you put in
front". That layer is three pieces, each doing the one job it is good at:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/production-stack.svg">
  <img alt="The production stack: callers, gateway, resolver, your IdP, Minimal Core, Postgres" src="docs/img/production-stack-light.svg">
</picture>

- **An identity provider** — Keycloak, Auth0, Okta, Entra ID, Google, any OIDC — answers "who is this",
  cryptographically. You almost certainly have one already.
- **A gateway** is the single door. It strips every identity header a client sends (those were never the
  client's to write) and asks the resolver about each request. A tested APISIX reference config ships
  with the resolver.
- **[minimal-auth-resolver](https://github.com/littlebitlabs/minimal-auth-resolver)** is the translator
  between the two worlds: credential in (an OIDC token, a minted workspace token, or your own endpoint's
  verdict), identity headers out — the same headers the backends this chain builds already read. Every
  check fails closed.

Notice what does *not* change: Core, and the backend the chain built. You are only swapping who writes
the identity headers — the caller in dev, the resolver in production — and making Core reachable through
the gateway alone. Three things to wire: your identity provider's user ids must equal the plan's seeded
`X-User-Id` values (the row rules bind them); each project gets its own workspace slug; and the agent's
MCP channel is routed deliberately — it authenticates with Minimal's own `LB-Access-Token`, which the
resolver would otherwise intercept. The database-login bounds the chain builds (triggers, unique indexes,
narrow grants) still hold even against a spoofed admin header — the worked example proves it — but that
is defense in depth, the last line behind the gateway, not a substitute for it.

## Repository layout

- `.claude/skills/` — the ten skills plus `shared/` (reference, bash lib, MCP helper). The canonical copy.
- `agent-skills/` — the chain adapter rendered into each coding agent's native format (one canonical file,
  `scripts/render-agent-skills.sh` generates the rest).
- `specs/minimal-skill-chain.md` — the design: pieces, what carries the value, risks, decisions.
- `examples/event-tickets/` — a complete chain-built backend (Core 0.62.13): plan file, SQL, definitions,
  check scripts, verification, command record.
- `examples/library-lending/` — the second run, on the latest Minimal (Core 0.69.2): the same artifacts plus
  the divergence notes vs 0.62.13.
- `examples/ironing-marketplace/` — the richest one: a two-sided marketplace with a web app, a step-by-step
  story with screenshots.

## From our blog

- [When the governed path becomes the easiest path](https://littlebitlabs.github.io/agents-vs-databases/posts/governed-path-easiest-path/)
- [What an agent passes through before it touches your data](https://littlebitlabs.github.io/agents-vs-databases/posts/what-an-agent-passes-through/)
- [All posts: Agents vs Databases](https://littlebitlabs.github.io/agents-vs-databases/)

## Security

See [SECURITY.md](SECURITY.md). Never commit `.state/`, `.env.local` or a Minimal server key.

## License

Not yet decided. Until a license is added, all rights reserved.
