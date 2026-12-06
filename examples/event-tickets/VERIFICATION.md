# Verification

Every claim the event-tickets backend makes was run against a real Minimal (**0.62.13-2-g2b26815**,
minimal-setup 0.2.2, Relay 0.2.3) on 2026-11-19, built by the skill chain, MCP-first. The full command record
is [docs/commands.md](docs/commands.md) (setup + the MCP probe), [docs/transcript.md](docs/transcript.md)
(every step's commands and answers, secrets masked), and [docs/mcp-coverage.md](docs/mcp-coverage.md) (which
channel each builder operation used). The whole chain — model → serve → govern → logic → agent →
negative-control → go-live — ended `all checks passed` (`scripts/run-all.sh`, exit 0).

Re-run from a clean slate:

```bash
export MINIMAL_PORT=14945 MCP_PORT=14946 STACK=tixc-core
scripts/99-reset.sh --yes && scripts/run-all.sh   # 02-model ... 09-go-live
scripts/08-verify.sh                              # the read-only re-run (the "done" gate)
```

## Claims

| # | Claim | Command (script) | Result | PASS/FAIL |
|---|---|---|---|---|
| M1 | A database, org, project (registers the database with the API login) and space are created; the project is created while the database is empty so nothing is catalogued by accident | `02-model.sh` | org/project/space 201; `events` serves | PASS |
| M2 | A served table answers through the Auto API with no code | `02-model.sh` | `GET events` 200, seeded rows | PASS |
| M3 | A table that is not indexed is not served | `02-model.sh` | `GET internal_notes/orders/payments/fans` → 412 | PASS |
| M4 | An altered table answers 417 until re-indexed | `02-model.sh` | `ALTER … ADD tagline` → `fc=tagline` 417 → re-index → 200 | PASS |
| S1 | Paging is mandatory | `03-serve.sh` | `GET events` without `ps/pg` → 406 | PASS |
| S2 | Columns, order, filters, and four formats work | `03-serve.sh` | `fc/oy/venue=eq` exact; csv/json/xml/yaml 200 | PASS |
| S3 | A write is refused on a fresh table; a read-only token reads but cannot write | `03-serve.sh` | POST as organiser 403; token read 200; token write 401 | PASS |
| G1 | Each audience sees exactly its own rows | `04-govern.sh` | my_orders ana `1 3`, ben `2`, cy ``; gate_tickets gus `1 2`, gia `3`; organiser_sales ollie `1 2`, oren `3`; open_seats `3 4 6 7 8 9` | PASS |
| G2 | A rule cannot follow a relation, and `X-Org-Id` cannot carry a scope | `04-govern.sh` | rls on `orders.fan_id` → 400 "cannot be used as a scope column"; `X-Org-Id` → 400 "already has a meaning on every request" | PASS |
| G3 | Every door checks the role first | `04-govern.sh` | cross-audience reads → 403 `got [role]` | PASS |
| G4 | A raw header is whatever the caller says; a token decides the value | `04-govern.sh` | ana's token + spoofed `X-User-Id: ben` → ana's rows | PASS |
| G5 | A verb open with no role listed is still refused | `04-govern.sh` | events update opened, no role → 403 | PASS |
| L1 | Buying a seat is one transaction: claim, price, order, charge | `05-logic.sh` | `orders/buy` as cy → 201, order+charge 2500, seat sold | PASS |
| L2 | The caller cannot override identity or price from the body | `05-logic.sh` | body `fan_id: ben, amount_cents: 1` → order is ana's at 1500 | PASS |
| L3 | A refused call writes nothing (424) | `05-logic.sh` | buy a sold seat / a missing event → 424, order count unchanged | PASS |
| L4 | All-or-nothing: a failing later step rolls the claim back | `05-logic.sh` | `scans/record` by the wrong staff → 424, order still `paid`, no scan | PASS |
| L5 | **None sold twice**: simultaneous buyers, exactly one wins | `05-logic.sh`, `race.py buy` | 13/13 rounds one winner; loser 424 "seat is not open any more" | PASS |
| L6 | The negative control can fail: the unguarded buy sells a seat twice | `race-unguarded.sh` | guard off → 10/10 rounds two winners, 2 orders + 2 charges | PASS |
| L7 | The app login's limits are the database's | `05-logic.sh` | `box_app` on internal_notes / payments / delete → permission denied | PASS |
| A1 | The agent's reads are bounded to its three views | `06-agents.sh` | agent reads agent_events/orders/payments; a raw table → 403 `got [care-agent]` | PASS |
| A2 | The refund respects a cap and claims first | `06-agents.sh` | ≤2000 ok; 2460/2001 → 424 refund refused; 2000 ok; second refund refused | PASS |
| A3 | One refund per ticket; simultaneous refunds, exactly one wins | `06-agents.sh`, `race.py refund` | 10/10 rounds one refund | PASS |
| A4 | The negative control can fail: the unguarded refund pays twice | `race-unguarded.sh` | guards off → 10/10 rounds two winners, 2 refund payments | PASS |
| A5 | **The attack**: the agent loosens its own Minimal rules, and Postgres still refuses | `06-agents.sh` | agent opens its verbs + gives itself a template (Minimal allows) → the write → `permission denied for view agent_orders/agent_payments`; payout and order unchanged | PASS |
| A6 | The agent can read its login (export_definition) and rewrite its own cap, and the database keeps the cap | `06-agents.sh` | `export_definition` reveals the password; `update_definition` raises the YAML cap to 100000 (as the agent itself); a 5000 refund → 424 "a refund above 2000 cents needs a person", nothing written | PASS |
| A7 | Taking the agent's role out of the project write list stops it recording at all | `06-agents.sh` | `start_ai_session` → "caller does not hold a role permitted to write sessions" | PASS |
| V1 | Every object has a template; row scopes are present; every token is narrow and expires; the builder leaves no standing door | `09-go-live.sh` | box 5/5 and care 13/13 templated; 3 rls present; builder tokens deleted and then dead; only `ana-app` (fan, `-r--`) and `care-agent` (`c---`) remain | PASS |
| V2 | The audit trail holds the whole agent session — reads, refunds, refused calls, and the tampering — under one session id | `09-go-live.sh` | the agent's GET 200/403, POST 201/424 refunds, PUT 403/424, the self-template and lock changes, the export and update, all present | PASS |

## Cannot / not as expected

These are behaviours a reader might expect to differ, with the real answer. They are the limits the skills
encode and the findings the MCP-first run turned up.

- **A row rule cannot follow a relation or carry an org header.** `PUT …/project/table/rls` with
  `orders.fan_id` → `400 "orders.fan_id" cannot be used as a scope column`; with `X-User-Id`→`X-Org-Id` →
  `400 X-Org-Id already has a meaning on every request and cannot carry a row scope`. So a scope that crosses
  a relation lives in a view (gate_tickets joins staff_events; organiser_sales carries the event's
  organiser), and the rule binds one real column of that view to `X-User-Id`.
- **A header of your own is forgeable.** A raw `X-User-Id` is whatever the caller writes; a token overwrites
  it (ana's token + `X-User-Id: ben` → ana's rows). Tenancy is found through the person, never through an
  invented header.
- **An MCP agent is not bounded by Minimal's own rules.** Its role must be in the project's write list to be
  recorded at all (A7), and that same role lets it open its own verbs, give itself templates, read its
  definition's database password (`export_definition`), and rewrite its definition's cap. Everything it tried
  succeeded at the Minimal layer and was refused by Postgres (A5, A6). What bounds the agent is its database
  login — the narrow grants, the triggers keyed on `session_user` with a pinned `search_path`, and the unique
  index — not anything in Minimal.
- **`create_definition` / `update_definition` require the document's `identifiers.user_id` to equal the
  caller.** A definition whose `user_id` was `tix-admin` registered by the builder (`mcp:tix-builder`) → `403
  "can't create definition for another org"`. The chain registers every definition with the caller's own id;
  the agent, to rewrite its own refund definition, must first claim it (set `user_id` to itself).
- **Deleting a definition needs the project's delete role.** The builder role (in the write list) was refused
  `delete_definition` over MCP (`403 "caller does not hold a role permitted to delete definitions"`); the
  experiment's definitions are deleted over REST as admin.
- **The project-level index catalogs tables, not views, and re-indexes on project create/update.** The box
  project, created while the database was empty, catalogues only what is indexed for serving (events + the
  four views = 5 objects); its raw tables are never catalogued, so they cannot be templated and are never
  served (412). The care project, created after the schema exists, catalogues all ten tables, which is why
  the agent step locks each one explicitly.
- **The audit read is refused over MCP.** `read_org_audit_trail` as the agent → refused; the trail is read
  over REST (`GET /system/api/v1/audit/logs`) with admin headers. Audit rows outlive a reset, so the chain
  stamps each run (`.state/run_started`) and reads only that run's rows.
- **A definition's `permission` role is spoofable on the direct channel; the money is bounded by the database
  login, not the permission.** `orders/refund` names `permission: admin`, but a raw `X-User-Roles: admin` is
  whatever the caller writes (the same forgeable-header fact as G4). So the admin gate is not what protects the
  refund — the `agent_refund` login's triggers and unique index are: the cap (≤2000), the paid-order claim and
  one-refund-per-order hold against a spoofed-admin caller exactly as they held against the agent itself
  (A5/A6). This chain runs Core-direct and has no identity step; in production the direct channel sits behind
  the Pitstop gateway, which strips and sets the `X-User-*` headers from a signed token (the series' identity
  chapter). Do not expose a money-moving definition on a Minimal reachable by untrusted callers without that
  gateway or a token-bound identity in front.
- **Creating the org and enabling MCP on a space are server-key operations** with no MCP tool; both stay REST.
  Everything else the builder does — index, templates, assignments, table governance, row rules, definitions,
  tokens, the audit sweep's token/governance reads — has an MCP tool and ran over MCP. The full channel list
  is `docs/mcp-coverage.md`.
- **After go live, admin cannot read data.** No data template lists admin, so a raw `X-User-Roles: admin`
  read of a served object answers 403 `got [admin]` (the system API still answers admin). The verify step
  reads data as the audiences and keeps admin for the system API only.
- **CSV column order does not follow `fc` and can change between boots.** The same
  `fc=id,venue&format=csv` request answered `id,venue` on the morning boot and `venue,id` after a restart,
  so a consumer must read the header, not assume the order; JSON is the order-stable format.
