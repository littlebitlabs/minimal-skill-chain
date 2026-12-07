# Verification

Every claim the ironing marketplace makes was run against a real Minimal (**0.69.2**, minimal-setup, Relay
0.2.4) on 2026-12-07, built by the skill chain. The whole chain - model, serve, govern, logic, agent,
negative control, go-live - ended `all checks passed` from a clean slate, and so did the read-only re-run
(`scripts/08-verify.sh`). Evidence: [docs/transcript.md](docs/transcript.md) (every command and answer,
secrets masked), [docs/race.out.txt](docs/race.out.txt), [docs/race-remind.out.txt](docs/race-remind.out.txt),
[docs/race-unguarded.out.txt](docs/race-unguarded.out.txt), [docs/mcp-coverage.md](docs/mcp-coverage.md).

| # | Claim | Command | Result | PASS/FAIL |
|---|---|---|---|---|
| 1 | The served tables answer as the Auto API with paging mandatory | GET settings, providers, customers | 200; no ps/pg 406; four formats | PASS |
| 2 | Orders, payments and reminders are served to nobody | GET orders / payments / reminders | 403 locked for read; mask 4095 | PASS |
| 3 | An altered table answers 417 until re-indexed | ALTER settings; GET fc=note | 417, then 200 | PASS |
| 4 | A read-only token replaces the five headers and cannot write | GET / POST providers with cara's token | 200 / 401 | PASS |
| 5 | A customer sees only their own profile and orders | GET customers, my_orders as cara, carl, cleo, cody | exact ids | PASS |
| 6 | A customer sees only providers whose radius covers them, with prices | GET providers_near_me | cara: paul pia; cleo: priya | PASS |
| 7 | A provider sees only their own profile and the jobs they won | GET providers, provider_jobs | exact ids | PASS |
| 8 | A request is broadcast to every provider who can take it, with no name, phone or address | GET open_requests | distance, pieces, price only | PASS |
| 9 | Each door checks the role; a token beats a spoofed X-User-Id | cross reads; spoofed header | 403; token's rows | PASS |
| 10 | A rule cannot follow a relation or use X-Org-Id | set_table_rls | 400 both | PASS |
| 11 | Signing up takes the id from the caller, never the body | POST accounts/register-customer, accounts/register-provider | 201; again 424 | PASS |
| 12 | A pickup request copies fee and address from the database | POST orders/request | 201; body values ignored | PASS |
| 13 | Pieces, price cap and open-order limit are enforced from settings | POST orders/request out of range | 424, nothing written | PASS |
| 14 | Radius, price cap, on/off switch and opening hours decide who may accept | POST accounts/update-provider then orders/accept | 424 when not allowed | PASS |
| 15 | The operator changes the platform while it runs, and it applies at once | POST settings/update | 201; unknown time zone 424 | PASS |
| 16 | A platform limit beats a looser value a provider stored | settings/update max radius and job limit | offers disappear | PASS |
| 17 | Moving inside a 1 km cell changes no distance | POST accounts/update-customer; GET providers_near_me | identical | PASS |
| 18 | The winner's price is fixed on accept and the address appears only then | POST orders/accept | 201; later price change ignored | PASS |
| 19 | A failing later step rolls the claim back | what-if copy of orders/accept | 424; order still requested | PASS |
| 20 | Only the winner advances the order, in order | POST orders/pickup, orders/pressed | 201; others 424 | PASS |
| 21 | Delivered and received counts must equal the pickup count | POST orders/deliver, orders/confirm | 424 on mismatch; DB CHECK too | PASS |
| 22 | One payment per order, amount computed server-side | POST payments/record | 201 amount 60; again 424 | PASS |
| 23 | The database keeps the winner and the counts whoever writes; the app login cannot delete | psql as iron_app | trigger, CHECK, permission denied | PASS |
| 24 | Five providers accept one order at once: exactly one wins | race.py accept (orders/accept) | 10 of 10 | PASS |
| 25 | One provider with a limit of one accepts five orders at once: one wins | race.py limit (orders/accept) | 10 of 10 | PASS |
| 26 | Five requests at once for one free slot: one order | race.py request (orders/request) | 10 of 10 | PASS |
| 27 | Two cash records at once: one payment | race.py pay (payments/record) | 10 of 10 | PASS |
| 28 | Two reminders at once: one reminder | race.py remind (reminders/record) | 10 of 10 | PASS |
| 29 | The races can fail: unguarded versions double-win | race.py --uri-suffix -unguarded | double wins in all five | PASS |
| 30 | The agent reads its two views and nothing else | MCP auto_read_rows agent_overdue_orders, agent_reminders, orders | rows / rows / 403 | PASS |
| 31 | The agent records one reminder per overdue order | MCP call_api reminders/record | ok; not due and repeat refused | PASS |
| 32 | The agent cannot update, widen its key, add a template or definition, or export one | MCP update, token, lock, template, definition tools | 401 / 400 / 403 | PASS |
| 33 | Even with the overdue rule removed from the YAML, the database refuses | rule-free what-if of reminders/record | trigger refuses | PASS |
| 34 | Every object has a template and every row rule is present | permission/all, table/rls | 10 + 8 objects, 6 rules | PASS |
| 35 | The builder leaves no token behind; all tokens are narrow and expire | delete_access_token; token/all | pass | PASS |
| 36 | The audit trail holds the agent's reads, writes and refusals | GET audit/logs | nothing missing | PASS |

## Cannot / not as expected

- **SQL `time` columns come back unreadable.** Both the Auto API and a definition's answer return them as
  objects with scrambled field names. Opening hours are therefore stored as `HH:MM` text with a CHECK.
- **A database error reaches the caller.** A CHECK violation answers 424 with the Postgres message,
  constraint name included.
- **Number formatting differs by channel:** the Auto API prints `10.00`, a definition's answer prints `10`.
- **The audit read is paged newest-first**, so a busy run must read every page.
- **A row rule binds one column of one object**, so each audience gets its own view.
- **The agent's role is in its project's read list only.** In the write list it could export the action's
  database password and run its own query with it. Row security also keeps that login to overdue orders.
  Re-run on 2026-12-07 after this change. One run missed one refused call in the paged audit read; the call
  was on the trail and the next clean run passed.
- **Creating the org and enabling MCP on a space need the server key** (REST). Deleting a definition needs
  the project's delete role.
- **Not proven here:** production sign-in. This runs Core-direct, so the caller writes the identity headers.
  See "Going to production" in the repository README.
- **Built but not tested:** request expiry, the weekly day off, the reminder grace period, and the platform
  override of a provider's price, minimum pieces and delivery time. (Tested: radius and job limit.)
- **Not built:** cancelling, handing back or disputing an order; push notifications; a payment gateway.

## Re-run

```bash
docker compose -p msk-ironing up -d          # in minimal-setup/compose
scripts/99-reset.sh --yes && scripts/run-all.sh
scripts/08-verify.sh
```
