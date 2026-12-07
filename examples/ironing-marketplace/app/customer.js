// The customer's screens: ask for a pickup, follow orders, confirm receipt, edit the profile.
async function customerScreen(main, tab, settings) {
  const [profile] = await read("customers");
  if (!profile) return main.append(customerForm(null, "Sign up", "accounts/register-customer"));
  if (tab === "profile") return main.append(customerForm(profile, "Save", "accounts/update-customer"));
  if (tab === "new") return newPickup(main, settings);
  return myOrders(main);
}

function customerForm(profile, button, action) {
  const spot = CONFIG.spots[0];
  const p = profile || { name: "", phone: "", address: spot.name, lat: spot.lat, lng: spot.lng };
  const form = formCard(profile ? "My profile" : "Sign up as a customer", [
    field("Name", "name", p.name, { required: true }),
    field("Phone", "phone", p.phone, { required: true }),
    field("Address", "address", p.address, { required: true }),
    spotPicker(),
    field("Latitude", "lat", p.lat, { type: "number", step: "any", required: true }),
    field("Longitude", "lng", p.lng, { type: "number", step: "any", required: true }),
  ], button, (v) => doing(act(action, v), "Saved.", () => location.reload()));
  return form;
}

function spotPicker() {
  const fill = (e) => {
    const spot = CONFIG.spots[e.target.value];
    if (!spot) return;
    const f = e.target.form.elements;
    f.lat.value = spot.lat;
    f.lng.value = spot.lng;
  };
  return el("label", {}, "Quick spot", el("select", { onchange: fill },
    el("option", { value: "" }, "choose..."), CONFIG.spots.map((s, i) => el("option", { value: i }, s.name))));
}

async function newPickup(main, settings) {
  const near = el("div", { class: "list" });
  main.append(
    formCard("Ask for a pickup", [
      field("How many clothes?", "piece_count", 5, { type: "number", min: settings.min_pieces, max: settings.max_pieces }),
      field("Most you will pay per piece", "price_cap", settings.default_price_per_piece,
        { type: "number", step: "any", min: settings.min_price_per_piece, max: settings.max_price_per_piece }),
    ], "Request pickup", (v) => doing(act("orders/request", v), "Sent to everyone nearby who fits your price.",
      () => { location.search = `?as=${me.id}&role=customer`; })),
    el("h2", {}, "Providers near you"), near);
  return async () => listInto(near, await read("providers_near_me", "oy=distance_km.as"), (p) =>
    el("article", { class: "card row" },
      el("div", {}, el("strong", {}, p.name), el("p", {}, `${p.kind} · ${p.distance_km} km away${p.open_now ? "" : " · closed now"}`)),
      el("div", { class: "price" }, money(p.price_per_piece), el("small", {}, "per piece"))),
    "No provider covers your address yet.");
}

async function myOrders(main) {
  const list = el("div", { class: "list" });
  main.append(list);
  const redraw = async () => listInto(list, await read("my_orders", "oy=id.ds"), (o) => customerOrder(o, redraw),
    "No orders yet. Ask for your first pickup.");
  return redraw;
}

function customerOrder(o, redraw) {
  const refresh = () => { document.activeElement.blur(); return redraw(); };
  return el("article", { class: "card" },
    el("h2", {}, `Order ${o.id} · ${o.picked_up_count ?? o.piece_count} pieces`),
    progress(o.status),
    o.provider_name
      ? el("p", {}, `${o.provider_name} · ${o.provider_phone} · ${money(o.price_per_piece)} a piece · total ${money(o.amount)}`)
      : el("p", {}, o.expired ? "Nobody took it in time. Please ask again."
          : `Waiting for a provider. You pay at most ${money(o.price_cap)} a piece.`),
    o.status === "delivered" && el("form", { class: "inline", onsubmit: (e) => {
        e.preventDefault();
        const count = values(e.target).piece_count;
        doing(act("orders/confirm", { order_id: o.id, piece_count: count }), "Thank you. Receipt confirmed.", refresh);
      } },
      field("Count what you received", "piece_count", "", { type: "number", required: true }),
      el("button", { type: "submit" }, "Confirm receipt")),
    o.paid_at && el("p", { class: "paid" }, `Cash ${money(o.paid_amount)} recorded ${when(o.paid_at)}`));
}
