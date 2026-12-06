# Verification

Every claim the library-lending backend makes was run against a real Minimal (**0.69.2**, minimal-setup
0.3.0, Relay 0.2.4) on 2026-12-06, built by the skill chain, MCP-first — the chain's first run on the latest
release and the per-upgrade regression against the 0.62.13 baseline
([../event-tickets/VERIFICATION.md](../event-tickets/VERIFICATION.md)). The full command record
is [docs/commands.md](docs/commands.md) (setup + the MCP probe), [docs/transcript.md](docs/transcript.md)
(every step's commands and answers, secrets masked), and [docs/mcp-coverage.md](docs/mcp-coverage.md) (which
channel each builder operation used). Every divergence from 0.62.13 is marked **DIVERGED** below and
explained in [docs/latest-minimal-notes.md](docs/latest-minimal-notes.md). The whole chain — model → serve →
govern → logic → agent → negative-control → go-live — ended `all checks passed` from a clean slate
(`scripts/99-reset.sh --yes && scripts/run-all.sh`, exit 0), then the read-only re-run (`scripts/08-verify.sh`)
ended `all checks passed` too.

Re-run from a clean slate:

```bash
export MINIMAL_PORT=15045 MCP_PORT=15046 STACK=mskc-core
scripts/99-reset.sh --yes && scripts/run-all.sh   # 02-model ... 09-go-live
scripts/08-verify.sh                              # the read-only re-run (the "done" gate)
```

## Claims

| # | Claim | Command (script) | Result | PASS/FAIL |
|---|---|---|---|---|
| M1 | A database, org, project (registers the database with the API login) and space are created; the project is created while the database is empty | `02-model.sh` | org/project/space 201; `books` serves | PASS |
| M2 | A served table answers through the Auto API with no code | `02-model.sh` | `GET books` 200, seeded rows | PASS |
| M3 | A table that is not opened is not served — **DIVERGED**: 0.69.2 auto-catalogues every table as DDL creates it, fully locked (mask 4095), so a hidden table answers 403 "locked for read for every caller" (was 412); only a nonexistent name answers 412 | `02-model.sh` | `GET members/librarians/branches/copies/loans/reminders` → 403 locked; `no_such_table` → 412; sweep: every hidden table mask 4095 | PASS |
| M4 | An altered table answers 417 until re-indexed | `02-model.sh` | `ALTER … ADD subtitle` → `fc=subtitle` 417 → re-index → 200 | PASS |
| S1 | Paging is mandatory | `03-serve.sh` | `GET books` without `ps/pg` → 406 | PASS |
| S2 | Columns, order, filters, and four formats work | `03-serve.sh` | `fc/oy/author=eq` exact; csv/json/xml/yaml 200 | PASS |
| S3 | A write is refused on a fresh table; a read-only token reads but cannot write — **DIVERGED**: the mask gate answers first, 403 "locked for create for every caller" (was "insufficient permissions … got [role]") | `03-serve.sh` | POST as librarian 403 locked; token read 200; token write 401 | PASS |
| G1 | Each audience sees exactly its own rows | `04-govern.sh` | my_loans mia `1 3`, max `2`, mo ``; branch_loans lena `1 3`, liam `2`; available_copies `1 2 5` | PASS |
| G2 | A rule cannot follow a relation, and `X-Org-Id` cannot carry a scope | `04-govern.sh` | rls on `loans.member_id` → 400 "cannot be used as a scope column"; `X-Org-Id` → 400 "already has a meaning on every request" | PASS |
| G3 | Every open door checks the role | `04-govern.sh` | cross-audience reads → 403 `got [role]` (unchanged once the verb is open) | PASS |
| G4 | A raw header is whatever the caller says; a token decides the value | `04-govern.sh` | mia's token + spoofed `X-User-Id: max` → mia's rows | PASS |
| G5 | A verb open with no role listed is still refused | `04-govern.sh` | books update opened, no role → 403 `got [member]` | PASS |
| L1 | Borrowing a copy is one transaction: claim, loan | `05-logic.sh` | `loans/borrow` as mo → 201, copy out, loan written | PASS |
| L2 | The caller cannot override identity or the due date from the body | `05-logic.sh` | body `member_id: max, due_date: 1999` → loan is mia's, due now()+14d | PASS |
| L3 | A refused call writes nothing (424) | `05-logic.sh` | borrow an out copy / a missing copy → 424, loan count unchanged | PASS |
| L4 | All-or-nothing: a failing later step rolls the claim back | `05-logic.sh` | `loans/return` by the wrong branch → 424, loan still `out`, copy still `out` | PASS |
| L5 | **No copy lent twice at once**: simultaneous borrowers, exactly one wins | `05-logic.sh`, `race.py borrow` | 13/13 rounds one winner; loser 424 "copy is not available" | PASS |
| L6 | The negative control can fail: the unguarded borrow lends a copy twice | `race-unguarded.sh` | guard off → 9/10 rounds two winners, 2 loans for one copy | PASS |
| L7 | The app login's limits are the database's | `05-logic.sh` | `lib_app` on members / reminders / delete → permission denied | PASS |
| A1 | The agent's reads are bounded to its two views | `06-agents.sh` | agent reads agent_overdue_loans/agent_reminders; a raw table → 403 locked | PASS |
| A2 | The reminder respects the overdue rule and claims first | `06-agents.sh` | overdue → 201; not due → 424 "reminder refused"; same loan again → 424; counts exact | PASS |
| A3 | One reminder per loan; simultaneous reminders, exactly one wins | `06-agents.sh`, `race.py remind` | 10/10 rounds one reminder | PASS |
| A4 | The negative control can fail: the unguarded reminder writes twice | `race-unguarded.sh` | guards off → 10/10 rounds two winners | PASS |
| A5 | The agent cannot loosen its own project's rules — **DIVERGED, hardening**: on 0.62.13 it could (and only Postgres refused); on 0.69.2 the Minimal layer refuses first: widening its own key → 400 "key_type may not grant a letter the presenting token lacks", lock/assign tools → 401 key_type; a template it creates (a `c` op, allowed) changes nothing it can use | `06-agents.sh` | every escalation refused; reminders count unchanged | PASS |
| A6 | The definition's YAML is not the bound — **DIVERGED in the middle leg**: `export_definition` still reveals the login password (unchanged: why the login is narrow); the agent's own `update_definition` is now refused 401 by key_type (on 0.62.13 it could claim and rewrite its cap); a rule-free YAML registered as a what-if is still held by the trigger ("a reminder is only for an overdue open loan"), nothing written | `06-agents.sh` | PASS |  PASS |
| A7 | Taking the agent's role out of the project write list stops it recording at all | `06-agents.sh` | `start_ai_session` → "caller does not hold a role permitted to write sessions"; a bare call → "recording this call failed and nothing was executed" | PASS |
| A8 | **New on 0.69.2 — the standing session**: a tools/call with no `X-Session-Id` works; `start_ai_session` still groups calls for the audit trail | `06-agents.sh` | bare `meta_list_tables` → ok | PASS |
| A9 | **New on 0.69.2 — no `mcp:` prefix**: the agent's MCP token is minted with the plain user id `lib-reminder` | `06-agents.sh` | token 201, `owner_id: lib-reminder` | PASS |
| V1 | Every object has a template (auto-catalogued raw tables included); row scopes are present; every token is narrow and expires; the builder leaves no standing door | `09-go-live.sh` | lending 10/10 and reminders 9/9 templated; 2 rls present; builder tokens deleted and then dead; only `mia-app` (member, `-r--`) and `reminder-agent` (`cr--`) remain | PASS |
| V2 | The audit trail holds the whole agent session — reads, reminders, refused calls, and every refused escalation — under one session id | `09-go-live.sh` | the agent's GET 200/403, POST 201/424 records, the 400 key-widening, the 201 template, the 401 lock/assign, the 401 definition rewrite, the export — all present | PASS |

## Cannot / not as expected

These are behaviours a reader might expect to differ, with the real answer — the limits the skills encode
and the findings this upgrade run turned up. The per-divergence detail is
[docs/latest-minimal-notes.md](docs/latest-minimal-notes.md).

- **Every table is auto-catalogued, fully locked, as DDL creates it** (0.69.2). "Hidden" no longer means
  "not in the catalog": it means mask 4095, answering 403 "locked for read for every caller". Only a name
  that does not exist in the database answers 412. Governance must template and lock the raw tables too.
- **A row rule cannot follow a relation or carry an org header** (unchanged). `loans.member_id` → 400; the
  branch scope lives in a view joining the librarians membership table, rule on `librarian_id` → `X-User-Id`.
- **A header of your own is forgeable; a token overwrites `X-User-Id`** (unchanged, G4).
- **key_type now gates each MCP tool's semantic verb** (0.69.2): reads need `r`, updates `u`. A `c---` agent
  token (the 0.62.13 shape) cannot even read its views (401). The working agent key is `cr--`.
- **A token may not mint a broader token** (0.69.2): 400 "key_type may not grant a letter the presenting
  token lacks". With verb gating, the baseline's A5/A6 "agent loosens its own rules" no longer reproduces at
  the Minimal layer; the database login remains the final line and is still proven (triggers, grants, the
  rule-free-YAML what-if).
- **`export_definition` still reveals the definition's login password** to any role that can call it — the
  standing reason the action login is narrow.
- **MCP sessions are standing** (0.69.2): no client session glue needed; recording still requires the role
  in the project's write list (A7), and the audit trail still groups a started session's calls under one id.
- **`create_definition`/`update_definition` require `identifiers.user_id` to equal the caller** (unchanged).
- **Deleting a definition needs the project's delete role** (unchanged): the builder is refused over MCP;
  deleted over REST as admin.
- **The audit read is refused over MCP for the agent** (unchanged): the trail is read over REST as admin,
  filtered by the run's start stamp (audit rows outlive a reset).
- **Creating the org and enabling MCP on a space are server-key REST operations** (unchanged). Everything
  else the builder does ran over MCP: see [docs/mcp-coverage.md](docs/mcp-coverage.md).
- **CSV column order does not follow `fc`** (unchanged): consumers read the header; JSON is order-stable.
- **A transient 417 "cached plan must not change result type"** can follow an ALTER + re-index once
  (0.69.2); the next request is clean.
- **`permission` on a definition is spoofable on the direct channel** (unchanged): this chain runs
  Core-direct with no identity layer, so the database login — not the role list — is what bounds the
  reminder, as the README's production warning says. Do not expose a built backend to untrusted callers
  without an identity gateway in front.

## How to re-run

1. Stack up (once): clone minimal-setup into `minimal-setup/`, `MINIMAL_PORT=15045 MCP_PORT=15046
   ./setup.sh <slug> <license> <license-secret>` in `compose/`, `COMPOSE_PROJECT_NAME=mskc-core` into
   `compose/.env`, `./fetch-binaries.sh`, `docker compose -p mskc-core up -d --build` ([docs/commands.md](docs/commands.md)).
2. `scripts/99-reset.sh --yes && scripts/run-all.sh` — the whole chain, stopping on the first FAIL,
   transcript to `docs/transcript.md`.
3. `scripts/08-verify.sh` — the read-only re-run; `all checks passed` is the done gate.
