# CHANGELOG.md — Keep a Changelog (https://keepachangelog.com)

## [Unreleased]
### Added
### Changed
### Fixed

## [0.7.4] - 2026-12-12
### Added
- README: a "From our blog" section near the bottom, linking the Agents vs Databases posts.
### Changed
### Fixed

## [0.7.3] - 2026-12-10
### Added
- `shared/lib.sh` gets the `render FILE` helper the logic skill already named: it prints a definition with every
  `__NAME__` filled from `.state/<name>`, so the secret is never written to a file. A missing state file stops
  the step with an error.
- `scripts/check-release.py`: the release check. Run after a version bump, it fails on any reference that still
  points at an older version: `VERSION` against the last tag, the CHANGELOG (nothing left under `[Unreleased]`,
  released sections unchanged since their tag), the rendered `agent-skills/`, the examples' generated
  collections (their OpenAPI `info.version` is `VERSION`), and any other `X.Y.Z` number in the tree that is
  neither `VERSION` nor a known baseline or format number.
### Changed
- The audit trail is read in one large page, not page by page: on Core 0.69.2 paging it repeats some rows and
  skips others, so a refused call can go unseen. Reference §3, the agent step and the go-live step say so.
- `scripts/sync-public.sh` refuses to sync while the release check fails.
### Fixed
- Step scripts no longer default to ports 3045/3046, which could aim a run's API calls at another Minimal on the
  default ports: `shared/lib.sh` takes `__MINIMAL_PORT__` and `__MCP_PORT__` from the plan's `stack:` (the model
  skill fills them), and an unfilled placeholder fails closed (private issue 2).
- `mcp.py` no longer crashes with a traceback on a refused call: an HTTP-level refusal (4xx) is answered like any
  other refusal, `{"isError": true, "result": {"http_status", "body"}}`, so `mcp_refused` and `mcp_ok` print an
  `ok` or `FAIL` line. A server fault (5xx) or no answer stops with one readable line and never counts as a
  refusal; `mcp.py tools` reports an error answer instead of a `KeyError` (private issue 3).
- Skill text that disagreed with itself or with the examples (private issue 4):
  - the agent's action names only the builder in `permission` (the agent skill said `admin`, and so did a YAML
    comment in the reference); a cap is checked only where the plan names one; the agent step gets a race bullet;
  - the model step names the builder token file `builder_<project>_token`, the string port `"5432"`, the project
    role lists, and the `sys:<admin>` user that MCP-on needs; govern points at `db/seed.sql` and `reads[].via`
    instead of plan sections that do not exist;
  - serve reads as a seeded user of the first audience, so the step can be re-run after govern;
  - verify says the claims table has five columns, `#` first, and that health requests may sit in `commands.md`.

## [0.7.2] - 2026-12-07
### Added
### Changed
### Fixed
- Records left from before the agent fix: the ironing example's saved run output and its agent-chapter
  picture now come from the fixed run, and two sentences in the library example that still said "write list"
  are corrected.

## [0.7.1] - 2026-12-07
### Added
### Changed
- The agent step puts a task agent in its project's **read list only**. On 0.69.2 that is enough to work, and
  `create_definition`, `create_permission_template` and `export_definition` are then refused. The action's
  database login also gets row security, so it sees only the rows it may act on. Applied to the
  library-lending and ironing-marketplace examples and re-run from a clean slate. 0.62.13 needed the write
  list; the event-tickets example, built on it, now says so.
### Fixed
- A task agent with the write role could export its action's database password, register its own query and
  read rows outside its job (private issue 1).
- README: the license section no longer says this is the private repository; the minimal-setup link points at
  the minimal-setup repository.

## [0.7.0] - 2026-12-07
### Added
- `examples/ironing-marketplace/`: a two-sided ironing marketplace built by the chain (36 claims, all
  PASS), with a web app, per-provider prices, configurable settings, a step-by-step story with screenshots
  and two Remotion films.
- `examples/ironing-marketplace/docs/skill-chain.md`: what each of the ten skills does, reads, writes and
  proves, and how to run the chain.
### Changed
- The ironing build film now explains the chain skill by skill; both films follow the Remotion skill's
  rules (fades, eased motion, premounted scenes).
- Correction: the example's film sources stay out of the public copy, so the two entries about films apply
  to the private repository only.
### Fixed

## [0.6.6] - 2026-12-07
### Added
- Light-theme variants of both README diagrams (`docs/img/*-light.svg`); the README now serves each
  reader's theme via `<picture>` + `prefers-color-scheme` — dark canvas on GitHub dark mode, light
  otherwise.
### Changed
### Fixed

## [0.6.5] - 2026-12-07
### Added
- Two README diagrams (`docs/img/`, hand-drawn SVG, no build step, dark canvas readable on both GitHub
  themes): `what-you-get.svg` — what you bring, the ten-step chain, and every deliverable (verification
  table, collections, map, records) at a glance; `production-stack.svg` — the complete production stack
  (callers → gateway → resolver ↔ your IdP → Core → Postgres) with the dev/prod header-writing contrast.
### Changed
### Fixed

## [0.6.4] - 2026-12-07
### Added
### Changed
- "Production warning" is now "Going to production": the same facts, told as the deployment recipe —
  identity is a layer in front of Core, three pieces each doing one job (your OIDC identity provider, the
  gateway as the single door, minimal-auth-resolver as the credential-to-headers translator) — instead of
  a warning. Core and the chain-built backend change nothing; SECURITY.md pointer updated.
### Fixed

## [0.6.3] - 2026-12-07
### Added
### Changed
- The production warning now points at a gateway anyone can deploy: the newly public
  [minimal-auth-resolver](https://github.com/littlebitlabs/minimal-auth-resolver) replaces the Pitstop
  example, with the three wiring points (user ids match the seeded `X-User-Id` values, one workspace per
  project, the agent's MCP channel routed deliberately).
### Fixed

## [0.6.2] - 2026-12-06
### Added
### Changed
- The verify skill's hand-off now also writes the backend map: step 4 runs
  `.claude/skills/shared/export-map.py` after VERIFICATION.md is final, so every run ships
  `docs/map.html` alongside `docs/collections/` without a manual step.
### Fixed

## [0.6.1] - 2026-12-06
### Changed
- The public-sync rules are declarative and fail closed: what never goes public is ONE list — the
  `export-ignore` lines of `.gitattributes` (PLAN.md, MEMORY.md, the rules file itself; .gitignore-style
  patterns). `git archive` drops those paths natively, and `scripts/sync-public.sh` now refuses to run
  if the rules are missing from HEAD or an ignored path shows up in the export.

## [0.6.0] - 2026-12-06
### Added
- The backend map: `.claude/skills/shared/export-map.py` renders `backend-plan.yaml` +
  `VERIFICATION.md` as `docs/map.html` — a single self-contained, offline, pannable/zoomable node
  canvas (audiences and the agent on the left, the org/project hub in the center, served objects and
  actions on the right with a green dot when every claim that mentions them is PASS, the agent's edges
  through an MCP channel node, and a claims side panel filterable by audience). Generated for both
  examples; no build step, no CDN, inline JS/SVG only. Cards drag to rearrange (edges follow);
  the header carries the Littlebit Labs mark and the canvas a made-with-Minimal badge.
### Changed
### Fixed

## [0.5.0] - 2026-12-06
### Added
- Full pitstop parity for the hand-off collections: Bruno (native `.bruno/` folder with
  `environments/local.bru`) and Insomnia (v4 export carrying its environment resource) join Postman and
  OpenAPI — four formats, an environment for the first three, all credential-free.
### Changed
- Action request bodies now carry only true caller inputs: a `?:name` produced by an earlier step (a lua
  `return` key or a prior `RETURNING` column/alias) is no longer emitted — the generated bodies now match
  the transcripts' real calls field-for-field.
### Fixed

## [0.4.0] - 2026-12-06
### Added
- The hand-off collections, leveraged from minimal-pitstop's per-dataset downloads:
  `.claude/skills/shared/export-collections.py` generates `docs/collections/` (Postman v2.1 collection +
  environment + OpenAPI 3.0) from `backend-plan.yaml` and `definitions/`, credential-free — every token
  variable ships EMPTY, pitstop's rule. Generated for both examples; every path cross-checked against the
  real transcripts (27/27) and the read requests replayed live on the stack (10/10 answered 200). The
  verify skill now ends with this hand-off.
### Changed
### Fixed

## [0.3.1] - 2026-12-06
### Added
- `scripts/sync-public.sh`: the public repository is now a one-commit-per-release snapshot with its own
  history, built from HEAD minus the private development logs (`PLAN.md`, `MEMORY.md`), which no longer
  go public at all.
### Changed
- Redacted internal traces from everything the public repository carries: the look-around docker surveys
  in both examples' command records mask unrelated stack names and machine paths (statuses and ports stay
  real, and each record says what is masked); the spec, shared reference and this changelog no longer name
  the private hand-build repos, machine paths, or the owner's initials.
### Fixed

## [0.3.0] - 2026-12-06
### Added
- `agent-skills/`: the chain adapter in every coding agent's native format (Cursor, Copilot, Codex,
  OpenCode, Windsurf, Cline, RooCode, Aider, Junie, Kiro, Antigravity, Hermes), rendered from one canonical
  `minimal-chain-SKILL.md` by `scripts/render-agent-skills.sh` — same pattern as minimal-pitstop's
  agent-skills folder. SHA256SUMS included; Claude Code stays native via `.claude/skills/`.
### Changed
### Fixed

## [0.2.0] - 2026-12-06
### Added
- Second full chain run, on the LATEST Minimal (Core 0.69.2, minimal-setup 0.3.0, Relay 0.2.4): the
  library-lending backend — `backend-plan.yaml`, `db/`, `definitions/`, `scripts/` (02→09, run-all,
  race harness + negative controls, reset), `docs/` (commands, transcript, mcp-coverage, race outputs),
  this run's `VERIFICATION.md` (30 claims, all PASS, clean-slate run-all + read-only verify both green).
- `docs/latest-minimal-notes.md`: every divergence vs the 0.62.13 baseline — tables auto-catalogued
  fully locked (hidden = 403, not 412), MCP standing sessions, unprefixed MCP user ids, key_type gating
  each tool's semantic verb (agent key is now `cr--`), a token may not mint a broader token (closes the
  baseline's "agent loosens its own rules" finding at the Minimal layer), new refusal messages, small
  operational gotchas.
### Changed
- The library-lending run is promoted to `examples/library-lending/` (its own README; records refreshed from
  a fresh clean-slate rerun, still 30/30 PASS); the repo root is clean again for the next chain run. Root
  README now names both examples and the 0.69.2 verification.
- `shared/reference.md` and the step skills now state the **0.69.2 baseline** (auto-catalogued fully-locked
  tables, hidden = 403; standing MCP sessions; unprefixed MCP user ids; key_type per-verb gating, agent key
  `cr--`; no broader-token minting; new refusal messages; the deprecated-fields note on definitions). The
  agent skill's attack step is now "the escalations": Minimal's gates refused in turn, then the database line
  proven with a builder-registered rule-free what-if. 0.62.13 behaviour stays recorded in
  `examples/event-tickets/` and `docs/latest-minimal-notes.md`.
### Fixed

## [0.1.0] - 2026-12-06
### Added
- The ten chain skills (`.claude/skills/`): plan, model, serve, govern, logic, agent, go-live, verify, reset,
  orchestrator, plus `shared/` (reference, bash lib, MCP helper). Lifted unchanged from the event-tickets
  chain build of 2026-11-19 (verified on Minimal Core 0.62.13: 28/28 claims PASS).
- The design spec (`specs/minimal-skill-chain.md`), including the owner's recorded decisions of 2026-11-19.
- The complete worked example (`examples/event-tickets/`): plan file, SQL, definitions, check scripts,
  VERIFICATION.md, command record and MCP-coverage table, copied from the tracked files of the original
  build (secrets were never committed there; `.state/` and the live stack are git-ignored).
- README for outside users (input, quickstart, human pause, framework notes for ADK/Dify, production
  warning), SECURITY.md, VERSION.
