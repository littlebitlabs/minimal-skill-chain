// Start: who are you, which tab, then redraw the lists every few seconds.
const TABS = {
  customer: [["orders", "My orders"], ["new", "New pickup"], ["profile", "Profile"]],
  provider: [["requests", "Nearby"], ["jobs", "My jobs"], ["profile", "Settings"]],
  operator: [["settings", "Settings"]],
};

function picker(main) {
  const link = (p) => el("a", { class: "person", href: `?as=${p.id}&role=${p.role}` }, el("strong", {}, p.id), el("small", {}, p.role));
  main.append(
    el("h1", {}, "Who are you?"),
    el("p", { class: "muted" }, "Development mode: pick a person. There are no passwords here."),
    el("div", { class: "people" }, CONFIG.people.map(link)),
    formCard("Or sign up", [
      field("Choose an id", "as", "", { required: true, pattern: "[a-z0-9_]{2,20}" }),
      choice("I am a", "role", "customer", [["customer", "customer"], ["provider", "provider"]]),
    ], "Continue", (v) => { location.search = new URLSearchParams(v).toString(); }));
}

function tabs(current) {
  return el("nav", {}, TABS[me.role].map(([id, text]) =>
    el("a", { href: `?as=${me.id}&role=${me.role}&tab=${id}`, class: id === current ? "on" : "" }, text)));
}

async function start() {
  const main = document.getElementById("main");
  if (!me.id || !TABS[me.role]) return picker(main);
  document.getElementById("who").append(`${me.id} · ${me.role} · `, el("a", { href: "/" }, "switch"));
  const [settings] = await read("settings");
  currency = settings.currency;
  document.getElementById("support").textContent = `Help: ${settings.support_phone}`;
  const tab = params.get("tab") || TABS[me.role][0][0];
  main.append(tabs(tab));
  if (me.role === "operator") return operatorScreen(main, settings);
  const screen = me.role === "customer" ? customerScreen : providerScreen;
  const redraw = await screen(main, tab, settings);
  if (typeof redraw !== "function") return;
  await redraw();
  setInterval(() => redraw().catch((e) => notice(e.message, true)), settings.refresh_seconds * 1000);
}

start().catch((e) => notice(e.message, true));
