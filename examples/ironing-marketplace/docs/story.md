# Building an ironing marketplace, step by step

## 1. The ask

"Uber for clothes ironing": ironmen and shops sign up with a location and a radius, a customer counts
clothes and asks for a pickup, everyone nearby sees it, one wins, presses and delivers. Cash is noted in a
ledger. An AI agent reminds about late orders, and can do nothing else.

How the chain works, skill by skill: [skill-chain.md](skill-chain.md).

## 2. Plan (`minimal-plan`)

- **What the skill did:** turned that paragraph into one file, [backend-plan.yaml](../backend-plan.yaml):
  who sees what, which writes are all-or-nothing actions, and what bounds the agent. It checked the plan
  against the platform's twelve hard limits.
- **What was proven:** nothing yet, on purpose. No container, no database, no API call.
- **Then it stopped.** A person reads the plan and says go.

### The first review

- **What was asked:** make radius, distance, price, durations, counts, opening hours and phone numbers
  configurable.
- **What changed in the plan:** every such number became data: one platform row an operator edits, plus
  each provider's own radius, hours and limits. Still nothing live.
- **Next change:** each provider sets their own price. So the customer sees nearby prices and names the
  most they will pay; only providers within it are offered the job, and the price locks on accept.
- **Two more catches before building:** an automated review noticed that exact distances would let people
  locate each other, so locations are now rounded to about 1 km.
- **Then the go.**

## 3. Model (`minimal-model`)

- **What the skill did:** made a database and logins, an organization and a project, wrote the schema in
  plain SQL and told Minimal which three tables to serve.
- **What was proven:** orders, payments and reminders answer "locked"; a changed table stays stale until
  re-indexed.

<img src="media/screenshots/build-01.png" alt="the model step's checks">

## 4. Serve and govern (`minimal-serve`, `minimal-govern`)

- **What the skills did:** every served table became an API with no code. Then one view and one rule per
  audience.
- **What was proven:** the same request returns different rows to different people, exactly the planned ids.
  A provider sees distance, pieces and price, never the address.

<img src="media/screenshots/build-02.png" alt="the serve step's checks">

<img src="media/screenshots/build-03.png" alt="the govern step's checks">

## 5. Logic (`minimal-logic`)

- **What the skill did:** thirteen writes became YAML files: ordered steps that all happen or none do.
- **What was proven:** exactly one winner when five providers accept at once, ten rounds out of ten. Counts
  must match. One payment per order, and the amount is never taken from the app.
- **A surprise:** Minimal returns SQL `time` columns as unreadable objects, so opening hours are stored as
  `HH:MM` text.

<img src="media/screenshots/build-04.png" alt="the logic step's checks">

## 6. The agent (`minimal-agent`)

- **What the skill did:** gave the AI reminder its own project and a database login that can only add a
  reminder for a late order.
- **What was proven:** it is refused when it asks for more, even after the rule is removed from its own
  definition.

<img src="media/screenshots/build-05.png" alt="the agent step's checks">

## 7. Can the race test fail? (`race-unguarded`)

- **What was proven:** with the guards switched off, every race produced two winners in ten rounds out of
  ten. A test that cannot fail proves nothing.

<img src="media/screenshots/build-06.png" alt="the negative control">

## 8. Go-live and verify

- **What the skills did:** swept the live system, deleted the builder's tokens and re-ran every read-only
  check. 36 claims, all passing: [VERIFICATION.md](../VERIFICATION.md).

<img src="media/screenshots/build-07.png" alt="go-live">

<img src="media/screenshots/build-map.png" alt="the backend map">

## 9. The app

Plain HTML and JavaScript on the served APIs only.

**Sign up, see prices, ask**

<p>
<img src="media/screenshots/01-who-are-you.png" alt="pick a person" width="260">
<img src="media/screenshots/02-customer-signs-up.png" alt="sign up" width="260">
<img src="media/screenshots/03-nearby-prices-and-request.png" alt="nearby prices and request" width="260">
</p>

**Broadcast, one winner**

<p>
<img src="media/screenshots/05-shop-sees-the-request.png" alt="the shop sees it" width="260">
<img src="media/screenshots/07-ironman-wins-it.png" alt="the ironman accepts" width="260">
<img src="media/screenshots/09-gone-for-everyone-else.png" alt="gone for the others" width="260">
</p>

**Pick up, press, deliver, with counts**

<p>
<img src="media/screenshots/08-address-appears-to-the-winner.png" alt="the address appears" width="260">
<img src="media/screenshots/11-wrong-count-refused.png" alt="wrong count refused" width="260">
<img src="media/screenshots/13-customer-counts.png" alt="the customer counts" width="260">
</p>

**Money, the agent's reminder, settings**

<p>
<img src="media/screenshots/15-cash-recorded.png" alt="cash recorded" width="260">
<img src="media/screenshots/16-the-agents-reminder.png" alt="the agent's reminder" width="260">
<img src="media/screenshots/18-operator-settings.png" alt="operator settings" width="260">
</p>
