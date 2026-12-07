// The provider's screens: requests nearby, my jobs with the next step, my settings.
const WEEKDAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

async function providerScreen(main, tab, settings) {
  const [profile] = await read("providers");
  if (!profile) return main.append(providerSignUp(settings));
  if (tab === "profile") return main.append(providerSettings(profile, settings));
  if (tab === "jobs") return myJobs(main);
  return openRequests(main);
}

function providerSignUp(settings) {
  const spot = CONFIG.spots[0];
  return formCard("Sign up as an ironman or a shop", [
    field("Name", "name", "", { required: true }),
    field("Phone", "phone", "", { required: true }),
    choice("I am", "kind", "ironman", [["ironman", "an ironman"], ["shop", "a shop"]]),
    spotPicker(),
    field("Latitude", "lat", spot.lat, { type: "number", step: "any", required: true }),
    field("Longitude", "lng", spot.lng, { type: "number", step: "any", required: true }),
    field("I travel up to (km)", "radius_km", settings.default_radius_km, { type: "number", step: "any", max: settings.max_radius_km }),
    field("My price per piece (0 = standard)", "price_per_piece", 0, { type: "number", step: "any" }),
  ], "Sign up", (v) => doing(act("accounts/register-provider", v), "Welcome.", () => location.reload()));
}

function providerSettings(p, settings) {
  return formCard("My settings", [
    el("label", { class: "check" }, el("input", { type: "checkbox", name: "accepting", checked: p.accepting }), "Taking new jobs"),
    field("Name", "name", p.name, { required: true }),
    field("Phone", "phone", p.phone, { required: true }),
    field("I travel up to (km)", "radius_km", p.radius_km, { type: "number", step: "any", max: settings.max_radius_km }),
    field("Price per piece (0 = standard)", "price_per_piece", p.price_per_piece ?? 0, { type: "number", step: "any" }),
    field("Opens at (blank = always)", "opens_at", p.opens_at, { type: "time" }),
    field("Closes at", "closes_at", p.closes_at, { type: "time" }),
    choice("Weekly day off", "weekly_off", p.weekly_off ?? -1, [[-1, "none"], ...WEEKDAYS.map((d, i) => [i, d])]),
    field("Most jobs at once (0 = platform)", "max_active_jobs", p.max_active_jobs ?? 0, { type: "number" }),
    field("Fewest pieces I take (0 = platform)", "min_pieces", p.min_pieces ?? 0, { type: "number" }),
    field("I deliver within hours (0 = platform)", "turnaround_hours", p.turnaround_hours ?? 0, { type: "number" }),
  ], "Save", (v) => doing(act("accounts/update-provider", { ...v, weekly_off: Number(v.weekly_off) }), "Saved.", () => location.reload()));
}

async function openRequests(main) {
  const list = el("div", { class: "list" });
  main.append(list);
  const redraw = async () => listInto(list, await read("open_requests", "oy=requested_at.ds"), (r) =>
    el("article", { class: "card row" },
      el("div", {},
        el("strong", {}, `${r.piece_count} pieces · ${r.distance_km} km`),
        el("p", {}, `${money(r.price_per_piece)} a piece · you would collect about ${money(r.estimate)}`)),
      el("button", { onclick: (e) => { e.target.blur(); doing(act("orders/accept", { order_id: r.id }), "It is yours. See My jobs.", redraw); } }, "Accept")),
    "No requests you can take right now.");
  return redraw;
}

async function myJobs(main) {
  const list = el("div", { class: "list" });
  main.append(list);
  const redraw = async () => listInto(list, await read("provider_jobs", "oy=id.ds"), (j) => job(j, redraw),
    "No jobs yet.");
  return redraw;
}

// the one thing this job needs next
function nextStep(j, redraw) {
  const send = (action, body, done) => {
    document.activeElement.blur();
    doing(act(action, { order_id: j.id, ...body }), done, redraw);
  };
  const button = (text, run) => el("button", { onclick: run }, text);
  const counted = (label, text, action, done) => el("form", { class: "inline", onsubmit: (e) => {
      e.preventDefault();
      send(action, values(e.target), done);
    } },
    field(label, "piece_count", "", { type: "number", required: true }), el("button", { type: "submit" }, text));
  if (j.status === "accepted") return counted("Count at the door", "Picked up", "orders/pickup", "Picked up.");
  if (j.status === "picked_up") return button("Mark pressed", () => send("orders/pressed", {}, "Pressed."));
  if (j.status === "pressed") return counted("Count at delivery", "Delivered", "orders/deliver", "Delivered.");
  if (j.status === "delivered") return el("p", {}, "Waiting for the customer to count and confirm.");
  if (!j.paid_at) return button(`Record cash ${money(j.amount)}`, () => send("payments/record", {}, "Cash recorded."));
  return el("p", { class: "paid" }, `Paid ${money(j.paid_amount)} in cash`);
}

function job(j, redraw) {
  return el("article", { class: "card" },
    el("h2", {}, `Order ${j.id} · ${j.picked_up_count ?? j.piece_count} pieces · ${money(j.amount)}`),
    j.reminded_at && j.status !== "completed" && j.status !== "delivered" && el("p", { class: "late" }, `Overdue reminder · was due ${when(j.due_at)}`),
    progress(j.status),
    el("p", {}, `${j.customer_name} · ${j.customer_phone}`),
    el("p", {}, j.address),
    el("p", { class: "muted" }, `Due ${when(j.due_at)}`),
    nextStep(j, redraw));
}
