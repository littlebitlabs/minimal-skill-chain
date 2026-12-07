# PressRun: an ironing marketplace on Minimal

> **Worked example.** Built by the skill chain on Minimal Core **0.69.2**: the backend from one problem
> statement, a small web app on its APIs, and the material to tell the story. All data is made up.

Ironmen and pressing shops sign up with a location and a radius. A customer counts their clothes and asks for
a pickup. Every provider nearby sees it; exactly one wins, picks up, presses and delivers. The customer counts
and confirms. Cash is noted in a ledger. An AI agent leaves one reminder on a late order, and can do nothing
else.

<p>
<img src="docs/media/screenshots/03-nearby-prices-and-request.png" width="260" alt="a customer asks for a pickup">
<img src="docs/media/screenshots/06-ironman-sees-the-same-request.png" width="260" alt="a provider sees the request">
<img src="docs/media/screenshots/08-address-appears-to-the-winner.png" width="260" alt="the winner gets the address">
</p>

## Where to look

| You want | Read |
|---|---|
| How the ten skills built it | [docs/skill-chain.md](docs/skill-chain.md) |
| The story, step by step, with pictures | [docs/story.md](docs/story.md) |
| What was designed | [backend-plan.yaml](backend-plan.yaml) |
| The database | [db/](db/) - plain SQL |
| The thirteen writes | [definitions/](definitions/) - one YAML file each |
| The app | [app/](app/) - plain HTML and JavaScript, a tiny Python server |
| What was proven | [VERIFICATION.md](VERIFICATION.md) |
| The APIs in Postman, Bruno, Insomnia, OpenAPI | [docs/collections/](docs/collections/) |
| The backend as a picture | [docs/map.html](docs/map.html) (open it in a browser) |

## The rules that matter

- **Broadcast and accept use one rule.** The view `open_requests` decides who may take a request (radius,
  price, hours, switch, job limit). `accept` re-checks that same view.
- **Exactly one wins.** Raced ten rounds, then raced again with the guards off to show the test can fail.
- **Privacy.** Name, phone and address appear only to the winner. Distances use locations rounded to about
  1 km, so nobody can locate anybody by moving around.
- **Everything tunable is data.** Prices, fee, limits, durations, hours, radius, phone numbers. A provider's
  own value can only be stricter than the platform's.
- **Counts must match.** Delivery and receipt must equal the count taken at pickup.

## Run it

You need Docker with Compose v2, `python3`, `curl`, `openssl` and a Minimal licence. Set up a stack as in the
root README, as its own compose project `msk-ironing` on ports 15145 and 15146 (every command used here is in
[docs/commands.md](docs/commands.md)). Then, from this folder:

```bash
export COMPOSE_DIR=$PWD/../../minimal-setup/compose
scripts/99-reset.sh --yes && scripts/run-all.sh    # build it from nothing; stops on the first FAIL
scripts/08-verify.sh                               # re-check without changing anything
scripts/reseed.sh                                  # put the sample data back
python3 app/server.py                              # then open http://127.0.0.1:15147
```

**The app is for development only.** It has no passwords: you pick who you are. In production an identity
provider and a gateway set those headers ("Going to production" in the root README).

## Not built

Cancelling, handing back or disputing an order; push notifications (the app polls); online payment; maps.
