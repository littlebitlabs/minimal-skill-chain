// Small helpers used by every screen: calling the API, building elements, forms.
const params = new URLSearchParams(location.search);
const me = { id: params.get("as"), role: params.get("role") };

const READ = "/minimal/api/rest/auto/v1/iron/mkt/pg/ironing/";
const ACT = "/minimal/api/rest/v1/iron/mkt/";
const headers = () => ({ "X-User-Id": me.id, "X-User-Roles": me.role, "Content-Type": "application/json" });

// read("my_orders", "oy=id.ds") -> rows. The database decides which rows are yours.
async function read(object, query = "") {
  const r = await fetch(`${READ}${object}?ps=100&pg=0&${query}`, { headers: headers() });
  if (!r.ok) throw new Error(await reason(r));
  return r.json();
}

// act("orders/accept", { order_id: 1 }) -> the action's answer, or an Error with the reason it was refused
async function act(action, body) {
  const r = await fetch(`${ACT}${action}?version=1`, { method: "POST", headers: headers(), body: JSON.stringify(body) });
  if (!r.ok) throw new Error(await reason(r));
  return r.json();
}

async function reason(response) {
  const answer = await response.json().catch(() => ({}));
  const said = /check\.lua:\d+: ([^\n]+)/.exec(answer.details || "");
  if (said) return said[1];
  if ((answer.details || "").includes("violates check constraint")) return "that value is not allowed";
  return answer.message || `the request failed (${response.status})`;
}

// el("button", { class: "big", onclick: go }, "Accept"). Text is always text, never HTML.
function el(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else if (value !== false && value != null) node.setAttribute(key, value === true ? "" : value);
  }
  node.append(...children.flat().filter((c) => c != null && c !== false));
  return node;
}

function notice(text, bad = false) {
  const box = document.getElementById("notice");
  box.textContent = text;
  box.className = bad ? "bad" : "good";
}

// run an action, say what happened, then redraw
async function doing(promise, done, redraw) {
  try {
    await promise;
    notice(done);
  } catch (e) {
    notice(e.message, true);
  }
  await redraw();
}

function field(label, name, value, props = {}) {
  return el("label", {}, label, el("input", { name, value: value ?? "", ...props }));
}

function choice(label, name, value, options) {
  const select = el("select", { name }, options.map(([v, text]) => el("option", { value: v }, text)));
  select.value = value;
  return el("label", {}, label, select);
}

// the values of a form; inputs of type number become numbers
function values(form) {
  const out = {};
  for (const input of form.elements) {
    if (!input.name) continue;
    if (input.type === "checkbox") out[input.name] = input.checked;
    else if (input.type === "number") out[input.name] = Number(input.value || 0);
    else out[input.name] = input.value;
  }
  return out;
}

function formCard(title, fields, button, onSubmit) {
  return el("form", { class: "card", onsubmit: (e) => { e.preventDefault(); onSubmit(values(e.target)); } },
    el("h2", {}, title), el("div", { class: "fields" }, fields), el("button", { type: "submit" }, button));
}

// redraw a list only when its data changed, and never under someone's typing
function listInto(box, rows, card, empty) {
  const seen = JSON.stringify(rows);
  if (box.dataset.seen === seen || box.contains(document.activeElement)) return;
  box.dataset.seen = seen;
  box.replaceChildren(...(rows.length ? rows.map(card) : [el("p", { class: "empty" }, empty)]));
}

const STEPS = ["requested", "accepted", "picked_up", "pressed", "delivered", "completed"];
function progress(status) {
  const at = STEPS.indexOf(status);
  return el("ol", { class: "steps" }, STEPS.map((s, i) => el("li", { class: i <= at ? "done" : "" }, s.replace("_", " "))));
}

let currency = "";
const money = (n) => (n == null ? "-" : `${currency}${Number(n).toFixed(2)}`);
const when = (t) => (t ? new Date(t).toLocaleString([], { dateStyle: "medium", timeStyle: "short" }) : "-");
