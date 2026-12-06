#!/usr/bin/env python3
"""The backend map: one run's backend-plan.yaml + VERIFICATION.md as an interactive node canvas.

Writes <run>/docs/map.html — a single self-contained page (inline JS/SVG, no CDN, works from
file://) that presents the chain-built backend the way apirails.com presents a workspace:
the audiences and the agent on the left, every line converging on the org/project hub, and a
grid of served-object and action cards fanning out on the right, each connection ending in a
status dot (green when every VERIFICATION claim that mentions the card is PASS). The agent's
path runs through an MCP channel node. Every card can be dragged to rearrange the canvas; the
edges follow. A floating panel bottom-right lists the claims with PASS badges — searchable,
filterable by status and by audience (the top tabs do the same).

usage: python3 export-map.py [run-dir]        # run-dir defaults to .
Needs only python3 + PyYAML. Nothing live is called; nothing in .state/ is read.

The Littlebit Labs mark is embedded below as a 48px data URI (the source,
minimal-setup/assets/littlebit-logo.png, is gitignored, so the script carries its own copy).
"""
import html as html_mod
import json, pathlib, re, sys

import yaml

LB_LOGO = "data:image/png;base64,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"

run = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
plan = yaml.safe_load((run / "backend-plan.yaml").read_text())

org, proj = plan["org"], plan["project"]
agent_proj = plan.get("agent_project") or {}
agent = plan.get("agent") or {}
space, stack = plan["space"], plan["stack"]

# ---- claims: the VERIFICATION.md table rows ---------------------------------------------------
claims = []
for line in (run / "VERIFICATION.md").read_text().splitlines():
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    if len(cells) != 5 or cells[0] in ("#", "") or set(cells[0]) <= {"-"}:
        continue
    claims.append({"id": cells[0], "claim": cells[1], "command": cells[2],
                   "result": cells[3], "status": "PASS" if cells[4].endswith("PASS") else "FAIL"})

# ---- nodes ------------------------------------------------------------------------------------
# left: the audiences; the agent is the audience with agent.role, or its own node when the plan
# keeps it out of audiences (event-tickets: the refund's caller is admin, not an audience).
audiences = [{"role": a["role"], "users": a["users"], "reads": a["reads"],
              "agent": a["role"] == agent.get("role")} for a in plan["audiences"]]
if agent and not any(a["agent"] for a in audiences):
    audiences.append({"role": agent["role"], "users": [agent.get("user_id", "mcp")],
                      "reads": [{"object": v, "kind": "view", "rule": None}
                                for v in agent.get("views") or []],
                      "agent": True})

# right: every served object once, then every action
objects, seen = [], set()
for a in audiences:
    for rd in a["reads"]:
        if rd["object"] not in seen:
            seen.add(rd["object"])
            objects.append({"name": rd["object"], "kind": rd.get("kind", "view"),
                            "rule": rd.get("rule")})
actions = [{"name": act["name"], "uri": act["uri"], "caller": act["caller"]}
           for act in plan.get("actions") or []]

# ---- which claims mention which node / audience (word match over claim+command+result) --------
def mentions(text, word):
    return re.search(r"(?<![\w/])" + re.escape(word) + r"(?![\w])", text) is not None

keys_of = {o["name"]: [o["name"]] for o in objects}
keys_of.update({a["name"]: [a["name"], a["uri"]] for a in actions})
for c in claims:
    text = f'{c["claim"]} {c["command"]} {c["result"]}'
    c["nodes"] = [n for n, ks in keys_of.items() if any(mentions(text, k) for k in ks)]
    c["audiences"] = []
    for a in audiences:
        keys = [a["role"]] + a["users"] + [r["object"] for r in a["reads"]]
        for act in actions:
            if act["caller"] == a["role"] or (a["agent"] and act["name"] == agent.get("action")):
                keys += [act["name"], act["uri"]]
        if any(mentions(text, k) for k in keys):
            c["audiences"].append(a["role"])

for node in objects + actions:
    hits = [c for c in claims if node["name"] in c["nodes"]]
    node["claims"] = [c["id"] for c in hits]
    node["status"] = ("none" if not hits
                      else "pass" if all(c["status"] == "PASS" for c in hits) else "fail")

# ---- what each audience may reach (the agent through MCP) -------------------------------------
reach = {}
for a in audiences:
    ids = [f'obj:{rd["object"]}' for rd in a["reads"]]
    if a["agent"]:
        if agent.get("action"):
            ids.append(f'act:{agent["action"]}')
    else:
        ids += [f'act:{act["name"]}' for act in actions if act["caller"] == a["role"]]
    reach[a["role"]] = ids

data = {
    "title": f'{org["name"]} — backend map',
    "hub": {"org": org["name"],
            "projects": [proj["id"]] + ([agent_proj["id"]] if agent_proj else []),
            "space": space, "port": stack.get("minimal_port"),
            "mcp_port": stack.get("mcp_port"), "db": proj.get("database", "")},
    "concept": (plan.get("concept") or "").strip(),
    "audiences": [{"role": a["role"], "users": a["users"], "agent": a["agent"]}
                  for a in audiences],
    "objects": objects, "actions": actions, "reach": reach, "claims": claims,
}

TEMPLATE = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>__TITLE__</title>
<style>
  :root { --bg:#fbfcfe; --panel:#ffffff; --ink:#28303f; --mut:#8a93a6; --line:#e7eaf2;
          --pass:#34c077; --fail:#ef4444; --none:#c3cad8; }
  * { box-sizing:border-box; margin:0; }
  html,body { height:100%; }
  body { background:var(--bg); color:var(--ink); display:flex; flex-direction:column;
         overflow:hidden;
         font:13px/1.45 -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif; }
  header { display:flex; align-items:center; gap:14px; padding:8px 18px;
           background:#fff; border-bottom:1px solid var(--line); z-index:5; }
  #lbmark { display:flex; align-items:center; gap:9px; }
  #lbmark img { width:26px; height:26px; }
  #lbmark .col { display:flex; flex-direction:column; line-height:1.15; }
  #lbmark .cap { font-size:9.5px; font-weight:600; letter-spacing:.09em; color:#9aa1b5;
                 text-transform:uppercase; white-space:nowrap; }
  header h1 { font-size:14.5px; font-weight:700; white-space:nowrap; }
  #tabs { display:flex; gap:6px; overflow-x:auto; }
  .tab { padding:5px 14px; border-radius:8px; border:1px solid transparent; cursor:pointer;
         font-size:12.5px; color:#4b5563; white-space:nowrap; user-select:none; }
  .tab.on { background:#fff; border-color:#d8dde8; box-shadow:0 1px 2px rgba(20,30,60,.06);
            color:var(--ink); font-weight:600; }
  header .sub { color:var(--mut); font-size:11.5px; margin-left:auto; white-space:nowrap;
                overflow:hidden; text-overflow:ellipsis; max-width:30%; }
  #wrap { position:relative; flex:1; min-height:0; }
  #canvas { position:absolute; inset:0; width:100%; height:100%; cursor:grab; touch-action:none;
            background-image:radial-gradient(#e2e6ef 1px, transparent 1px);
            background-size:24px 24px; }
  #canvas:active { cursor:grabbing; }
  svg text { pointer-events:none; }
  .card { cursor:grab; transition:opacity .15s; } .card.dim { opacity:.3; }
  .edge { fill:none; stroke-width:1.4; transition:opacity .15s; }
  .edge.dim, .dot.dim { opacity:.08; }
  #corner { position:absolute; left:14px; bottom:12px; display:flex; gap:8px; z-index:4; }
  .chipfl { background:#fff; border:1px solid var(--line); border-radius:999px;
            padding:4px 12px; color:var(--mut); font-size:11px; display:flex;
            align-items:center; gap:6px; }
  .chipfl b { color:#39414f; font-weight:700; }
  .chipfl svg { width:14px; height:14px; display:block; }
  /* ---- floating claims panel (the reference's connectors panel) ---- */
  #panel { position:absolute; right:16px; bottom:14px; width:min(620px, 72%);
           max-height:52%; display:flex; flex-direction:column; z-index:6;
           background:var(--panel); border:1px solid #dde2ec; border-radius:14px;
           box-shadow:0 12px 40px rgba(25,35,65,.13); overflow:hidden; }
  #phead { display:flex; align-items:center; gap:10px; padding:10px 14px;
           border-bottom:1px solid var(--line); cursor:pointer; user-select:none; }
  #phead .chev { color:#9aa1b5; font-size:11px; transition:transform .15s; }
  #panel.closed #pbody { display:none; }
  #panel.closed #phead { border-bottom:none; }
  #panel.closed .chev { transform:rotate(180deg); }
  #phead .t { font-size:11.5px; font-weight:700; letter-spacing:.06em; color:#6b7280;
              text-transform:uppercase; }
  .pill { background:#e9f9f0; color:#157347; border:1px solid #bfe9d2; border-radius:999px;
          padding:1px 9px; font-size:11px; font-weight:700; margin-left:auto; }
  .pill.bad { background:#fdecec; color:#b91c1c; border-color:#f5c2c2; }
  #pbody { display:flex; min-height:0; flex:1; }
  #pfilters { width:168px; border-right:1px solid var(--line); padding:10px 0;
              overflow-y:auto; flex:none; }
  .ptitle { font-size:10px; font-weight:700; letter-spacing:.08em; color:#9aa1b5;
            padding:6px 14px 4px; }
  .frow { display:flex; align-items:center; gap:7px; padding:4px 14px; cursor:pointer;
          font-size:12px; color:#4b5563; user-select:none; }
  .frow:hover { background:#f5f7fb; } .frow.on { color:var(--ink); font-weight:600; }
  .frow .sw { width:8px; height:8px; border-radius:50%; flex:none; }
  .frow .n { margin-left:auto; color:#b2b9c9; font-size:11px; }
  #plist { flex:1; min-width:0; display:flex; flex-direction:column; }
  #psearch { margin:10px 12px 0; padding:6px 10px; border:1px solid var(--line);
             border-radius:8px; font-size:12px; outline:none; width:calc(100% - 24px); }
  #psearch:focus { border-color:#b9c4dd; }
  #pcount { color:var(--mut); font-size:11px; padding:7px 14px 2px; }
  #claims { overflow-y:auto; padding:4px 12px 12px; }
  .claim { border:1px solid var(--line); border-radius:10px; padding:8px 10px; margin-top:8px;
           background:#fff; }
  .claim .row { display:flex; align-items:center; gap:7px; margin-bottom:4px; flex-wrap:wrap; }
  .cid { font-weight:700; font-size:12px; }
  .badge { border-radius:5px; padding:1px 7px; font-size:10.5px; font-weight:700; }
  .badge.PASS { background:var(--pass); color:#fff; } .badge.FAIL { background:var(--fail); color:#fff; }
  .badge.cmd { background:#eef1f8; color:#5b6472;
               font-family:ui-monospace, SFMono-Regular, Menlo, monospace; font-weight:500; }
  .ctext { font-size:12px; color:#3a4254; }
  .empty { color:var(--mut); padding:14px 4px; font-size:12px; }
  @media (max-width: 760px) { #pfilters { display:none; } #panel { width:92%; }
                              #lbmark .col { display:none; } }
</style>
</head>
<body>
<header>
  <div id="lbmark"><img src="__LBLOGO__" alt="Littlebit Labs">
    <div class="col"><span class="cap">Littlebit Labs</span><h1>__TITLE__</h1></div>
  </div>
  <div id="tabs"></div>
  <span class="sub">__SUBTITLE__</span>
</header>
<div id="wrap">
  <svg id="canvas" xmlns="http://www.w3.org/2000/svg"><g id="world"></g></svg>
  <div id="corner">
    <span class="chipfl">drag cards to rearrange · drag the canvas to pan · scroll to zoom</span>
    <span class="chipfl">made with
      <svg viewBox="0 0 24 24"><rect width="24" height="24" rx="6" fill="#28303f"/>
        <path d="M6.5 17V7.5l5.5 6 5.5-6V17" fill="none" stroke="#fff" stroke-width="2"
              stroke-linecap="round" stroke-linejoin="round"/></svg>
      <b>Minimal</b></span>
  </div>
  <div id="panel">
    <div id="phead"><span class="t">Verification claims (<span id="ptotal"></span>)</span>
      <span id="passpill" class="pill"></span><span class="chev">▾</span></div>
    <div id="pbody">
      <div id="pfilters">
        <div class="ptitle">STATUS</div><div id="fstatus"></div>
        <div class="ptitle" style="margin-top:6px">AUDIENCES</div><div id="faud"></div>
      </div>
      <div id="plist">
        <input id="psearch" type="search" placeholder="Search claims...">
        <div id="pcount"></div>
        <div id="claims"></div>
      </div>
    </div>
  </div>
</div>
<script>
const DATA = __DATA__;
const AUDC = ["#4c6fff","#e8871e","#8b5cf6","#0ea5a3","#db2777","#4b5563"];
const TILE = [["#eef2ff","#4c6fff"],["#fff3e4","#c2660a"],["#f1ecfe","#7c4dcc"],
              ["#e4f7f6","#0c8a88"],["#fdeef5","#c0266f"],["#eaf6ea","#2e7d32"],
              ["#fdf0e6","#b45309"],["#e8f1fd","#1d4ed8"]];
const DOT = {pass:"#34c077", fail:"#ef4444", none:"#c3cad8"};
const audColor = {};
DATA.audiences.forEach((a,i)=>audColor[a.role]=AUDC[i%AUDC.length]);

// ---- layout ----------------------------------------------------------------------------------
const right = DATA.objects.map(o=>({id:"obj:"+o.name, ...o}))
  .concat(DATA.actions.map(a=>({id:"act:"+a.name, action:true, ...a})));
const COLS = right.length > 4 ? 3 : 2, CW = 236, CH = 58, GX = 26, GY = 24;
const rows = Math.ceil(right.length/COLS);
const gridX = 744, gridTop = 100;
const gridH = rows*(CH+GY)-GY;
const W = gridX + COLS*(CW+GX) + 30;
const H = Math.max(620, gridTop + gridH + 80);
const hubY = gridTop + gridH/2;
const pos = {};
right.forEach((n,i)=>{
  pos[n.id] = {x:gridX + (i%COLS)*(CW+GX), y:gridTop + Math.floor(i/COLS)*(CH+GY), w:CW, h:CH};
});
pos["hub"] = {x:430, y:hubY-44, w:208, h:88};
const nA = DATA.audiences.length;
DATA.audiences.forEach((a,i)=>{
  pos["aud:"+a.role] = {x:56, y:hubY + (i-(nA-1)/2)*78 - 22, w:196, h:44};
});
const agentRole = (DATA.audiences.find(a=>a.agent)||{}).role;
if (agentRole) {
  const ap = pos["aud:"+agentRole];
  pos["mcp"] = {x:ap.x+ap.w+36, y:ap.y+ap.h+26, w:92, h:36};
}
const offs = {};   // drag offsets per node id
function gpos(id){
  const p=pos[id], o=offs[id];
  return o ? {x:p.x+o.dx, y:p.y+o.dy, w:p.w, h:p.h} : p;
}

// ---- svg helpers -----------------------------------------------------------------------------
const svg=document.getElementById("canvas"), world=document.getElementById("world");
function el(tag, attrs, parent){
  const e=document.createElementNS("http://www.w3.org/2000/svg",tag);
  for(const k in attrs) e.setAttribute(k,attrs[k]);
  (parent||world).appendChild(e); return e;
}
function label(x,y,text,size,weight,fill,anchor,parent){
  const t=el("text",{x,y,"font-size":size,"font-weight":weight||400,fill:fill||"#28303f",
                     "text-anchor":anchor||"start"},parent);
  t.textContent=text; return t;
}
function bez(a,b){
  const x1=a.x+a.w, y1=a.y+a.h/2, x2=b.x, y2=b.y+b.h/2, mx=(x1+x2)/2;
  return `M ${x1} ${y1} C ${mx} ${y1}, ${mx} ${y2}, ${x2-7} ${y2}`;
}

// ---- edges: audiences converge on the hub; the hub fans out to every card --------------------
const allEdges=[], audEdges=[], hubEdges=[];
function edge(from,to,attrs){
  const p=el("path",{d:bez(gpos(from),gpos(to)),class:"edge",...attrs});
  allEdges.push({el:p,from,to}); return p;
}
DATA.audiences.forEach(a=>{
  const src="aud:"+a.role, c=audColor[a.role];
  if(a.agent && pos["mcp"]){
    audEdges.push({els:[edge(src,"mcp",{stroke:c,"stroke-dasharray":"5 4",opacity:.55}),
                        edge("mcp","hub",{stroke:c,"stroke-dasharray":"5 4",opacity:.55})],
                   role:a.role});
  } else {
    audEdges.push({els:[edge(src,"hub",{stroke:c,opacity:.55})], role:a.role});
  }
});
right.forEach(n=>{
  const p=edge("hub",n.id,{stroke:"#c5cbda","stroke-dasharray":"4 4",opacity:.8});
  const t=gpos(n.id);
  const d=el("circle",{cx:t.x-7,cy:t.y+t.h/2,r:3.4,fill:DOT[n.status],class:"dot"});
  hubEdges.push({el:p,dot:d,id:n.id});
});
function redrawEdges(){
  allEdges.forEach(e=>e.el.setAttribute("d",bez(gpos(e.from),gpos(e.to))));
  hubEdges.forEach(e=>{const t=gpos(e.id);
    e.dot.setAttribute("cx",t.x-7); e.dot.setAttribute("cy",t.y+t.h/2);});
}

// ---- dragging a card (click = filter, drag = rearrange) ---------------------------------------
let vt={x:0,y:0,k:1};
function makeDraggable(g,id,onClick){
  let st=null;
  g.addEventListener("pointerdown",e=>{
    e.stopPropagation();
    const o=offs[id]||(offs[id]={dx:0,dy:0});
    st={px:e.clientX,py:e.clientY,odx:o.dx,ody:o.dy,moved:false};
    g.setPointerCapture(e.pointerId);
  });
  g.addEventListener("pointermove",e=>{
    if(!st) return;
    const dx=(e.clientX-st.px)/vt.k, dy=(e.clientY-st.py)/vt.k;
    if(Math.abs(dx)+Math.abs(dy)>3) st.moved=true;
    const o=offs[id]; o.dx=st.odx+dx; o.dy=st.ody+dy;
    g.setAttribute("transform","translate("+o.dx+","+o.dy+")");
    redrawEdges();
  });
  g.addEventListener("pointerup",()=>{
    if(!st) return;
    const moved=st.moved; st=null;
    if(!moved && onClick) onClick();
  });
  g.addEventListener("click",e=>e.stopPropagation());
}

// ---- hub --------------------------------------------------------------------------------------
(function(){
  const h=pos["hub"], g=el("g",{class:"card"});
  el("rect",{x:h.x,y:h.y,width:h.w,height:h.h,rx:14,fill:"#f4f7ff",stroke:"#b9c6ea",
             "stroke-width":1.4},g);
  el("circle",{cx:h.x,cy:h.y+h.h/2,r:3.2,fill:"#8fa3d8"},g);
  el("circle",{cx:h.x+h.w,cy:h.y+h.h/2,r:3.2,fill:"#8fa3d8"},g);
  label(h.x+h.w/2,h.y+26,DATA.hub.org,14,700,null,"middle",g);
  label(h.x+h.w/2,h.y+44,"projects: "+DATA.hub.projects.join(" · "),10.5,400,"#6b7280","middle",g);
  label(h.x+h.w/2,h.y+60,"space "+DATA.hub.space+" · db "+DATA.hub.db,10.5,400,"#6b7280","middle",g);
  label(h.x+h.w/2,h.y+76,"API :"+DATA.hub.port+" · MCP :"+DATA.hub.mcp_port,10.5,400,"#6b7280","middle",g);
  makeDraggable(g,"hub",null);
})();

// ---- cards ------------------------------------------------------------------------------------
function tile(g,x,y,glyph,ci){
  const [bg,fg]=TILE[ci%TILE.length];
  el("rect",{x,y,width:26,height:26,rx:7,fill:bg},g);
  label(x+13,y+18,glyph,13,700,fg,"middle",g);
}
function card(id,glyph,ci,title,sub,opts){
  const p=pos[id], g=el("g",{class:"card","data-id":id});
  el("rect",{x:p.x,y:p.y,width:p.w,height:p.h,rx:11,fill:"#fff",
             stroke:opts.stroke||"#dfe3ee","stroke-width":1.2,
             "stroke-dasharray":opts.dashed?"6 4":"none"},g);
  tile(g,p.x+10,p.y+(p.h-26)/2,glyph,ci);
  label(p.x+46,p.y+p.h/2-3,title,12.5,600,null,null,g);
  if(sub) label(p.x+46,p.y+p.h/2+13,sub,10,400,"#8a93a6",null,g);
  makeDraggable(g,id,opts.click);
  return g;
}
DATA.audiences.forEach((a,i)=>{
  card("aud:"+a.role, a.agent?"🤖":a.role[0].toUpperCase(), i, a.role, a.users.join(", "),
       {stroke:audColor[a.role]+"66", dashed:a.agent, click:()=>setAudience(
          state.aud===a.role?null:a.role)});
});
if(pos["mcp"]){
  const p=pos["mcp"], g=el("g",{class:"card","data-id":"mcp"});
  el("rect",{x:p.x,y:p.y,width:p.w,height:p.h,rx:9,fill:"#fff",stroke:"#c9b9f2",
             "stroke-width":1.2,"stroke-dasharray":"6 4"},g);
  label(p.x+p.w/2,p.y+16,"MCP",11,700,"#7c4dcc","middle",g);
  label(p.x+p.w/2,p.y+28,"channel",9.5,400,"#8a93a6","middle",g);
  makeDraggable(g,"mcp",null);
}
right.forEach((n,i)=>{
  const sub = n.action ? n.uri : n.kind + (n.rule ? " · rule: "+n.rule : " · open read");
  card(n.id, n.action?"ƒ":n.name[0].toUpperCase(), i+2, n.name, sub,
       {click:()=>setNode(state.node===n.name?null:n)});
});
label(56, hubY-(nA-1)/2*78-40, "AGENTS & AUDIENCES", 10, 700, "#9aa1b5");
label(gridX, gridTop-18, "SERVED OBJECTS & ACTIONS", 10, 700, "#9aa1b5");

// ---- pan / zoom -------------------------------------------------------------------------------
let drag=null;
function apply(){ world.setAttribute("transform",
  "translate("+vt.x+","+vt.y+") scale("+vt.k+")"); }
function fit(){
  const r=svg.getBoundingClientRect();
  vt.k=Math.min(r.width/W, r.height/H, 1.15)*0.95;
  vt.x=(r.width-W*vt.k)/2; vt.y=Math.max(10,(r.height-H*vt.k)/2-r.height*0.05); apply();
}
svg.addEventListener("wheel",e=>{
  e.preventDefault();
  const f=e.deltaY<0?1.12:0.89, k=Math.min(3,Math.max(0.2,vt.k*f));
  const r=svg.getBoundingClientRect(), px=e.clientX-r.left, py=e.clientY-r.top;
  vt.x=px-(px-vt.x)*k/vt.k; vt.y=py-(py-vt.y)*k/vt.k; vt.k=k; apply();
},{passive:false});
svg.addEventListener("pointerdown",e=>{drag={x:e.clientX,y:e.clientY};
  svg.setPointerCapture(e.pointerId);});
svg.addEventListener("pointermove",e=>{ if(!drag)return;
  vt.x+=e.clientX-drag.x; vt.y+=e.clientY-drag.y; drag={x:e.clientX,y:e.clientY}; apply();});
svg.addEventListener("pointerup",()=>drag=null);
svg.addEventListener("click",()=>{ if(state.node) setNode(null); });
window.addEventListener("resize",fit);
fit();

// ---- filters + claims panel -------------------------------------------------------------------
const state = {aud:null, node:null, q:"", status:{PASS:true, FAIL:true}};
const tabsEl=document.getElementById("tabs");
[{key:null,text:"All"}].concat(DATA.audiences.map(a=>({key:a.role,text:a.role})))
  .forEach(t=>{
    const d=document.createElement("div"); d.className="tab"; d.textContent=t.text;
    d.dataset.key=t.key||""; d.onclick=()=>setAudience(t.key);
    tabsEl.appendChild(d);
  });
const fstat=document.getElementById("fstatus");
["PASS","FAIL"].forEach(s=>{
  const n=DATA.claims.filter(c=>c.status===s).length;
  const d=document.createElement("div"); d.className="frow on";
  d.innerHTML='<span class="sw"></span><span></span><span class="n"></span>';
  d.querySelector(".sw").style.background = s==="PASS"?DOT.pass:DOT.fail;
  d.children[1].textContent=s.toLowerCase(); d.querySelector(".n").textContent=n;
  d.onclick=()=>{state.status[s]=!state.status[s]; d.classList.toggle("on",state.status[s]); render();};
  fstat.appendChild(d);
});
const faud=document.getElementById("faud");
DATA.audiences.forEach(a=>{
  const n=DATA.claims.filter(c=>c.audiences.includes(a.role)).length;
  const d=document.createElement("div"); d.className="frow"; d.dataset.key=a.role;
  d.innerHTML='<span class="sw"></span><span></span><span class="n"></span>';
  d.querySelector(".sw").style.background=audColor[a.role];
  d.children[1].textContent=a.role; d.querySelector(".n").textContent=n;
  d.onclick=()=>setAudience(state.aud===a.role?null:a.role);
  faud.appendChild(d);
});
document.getElementById("psearch").addEventListener("input",e=>{
  state.q=e.target.value.toLowerCase(); render();});

function setAudience(role){
  state.aud=role; state.node=null;
  document.querySelectorAll(".tab").forEach(d=>
    d.classList.toggle("on", role?d.dataset.key===role:d.dataset.key===""));
  document.querySelectorAll("#faud .frow").forEach(d=>
    d.classList.toggle("on", d.dataset.key===role));
  const ok = role ? new Set(DATA.reach[role]) : null;
  audEdges.forEach(e=>e.els.forEach(p=>p.classList.toggle("dim", !!role && e.role!==role)));
  hubEdges.forEach(e=>{
    const dim = ok && !ok.has(e.id);
    e.el.classList.toggle("dim",dim); e.dot.classList.toggle("dim",dim);
  });
  document.querySelectorAll(".card").forEach(g=>{
    const id=g.dataset.id; if(!id || id==="hub") return;
    let dim=false;
    if(ok && id==="mcp") dim = role!==agentRole;
    else if(ok && id.startsWith("aud:")) dim = id!=="aud:"+role;
    else if(ok) dim = !ok.has(id);
    g.classList.toggle("dim",dim);
  });
  render();
}
function setNode(n){
  state.node = n ? n.name : null; render();
  hubEdges.forEach(e=>{e.el.classList.toggle("dim", !!n && e.id!==n.id);
                       e.dot.classList.toggle("dim", !!n && e.id!==n.id);});
  if(!n && !state.aud) setAudience(null);
}
function render(){
  let list=DATA.claims.filter(c=>state.status[c.status]);
  if(state.aud) list=list.filter(c=>c.audiences.includes(state.aud));
  if(state.node) list=list.filter(c=>c.nodes.includes(state.node));
  if(state.q) list=list.filter(c=>(c.id+" "+c.claim+" "+c.command).toLowerCase().includes(state.q));
  const box=document.getElementById("claims"); box.innerHTML="";
  const what=[state.node&&("card "+state.node), state.aud&&("audience "+state.aud),
              state.q&&"search"].filter(Boolean).join(" · ");
  document.getElementById("pcount").textContent =
    list.length+" of "+DATA.claims.length+(what?" — "+what:"");
  if(!list.length){ const d=document.createElement("div"); d.className="empty";
    d.textContent="No claims match this filter."; box.appendChild(d); return; }
  list.forEach(c=>{
    const d=document.createElement("div"); d.className="claim";
    d.innerHTML='<div class="row"><span class="cid"></span><span class="badge '+c.status+'">'
      +c.status+'</span><span class="badge cmd"></span></div><div class="ctext"></div>';
    d.querySelector(".cid").textContent=c.id;
    d.querySelector(".cmd").textContent=c.command.replace(/`/g,"");
    d.querySelector(".ctext").textContent=c.claim.replace(/\*\*/g,"").replace(/`/g,"");
    box.appendChild(d);
  });
}
const panelEl=document.getElementById("panel");
document.getElementById("phead").addEventListener("click",()=>
  panelEl.classList.toggle("closed"));
if (window.innerWidth < 1100) panelEl.classList.add("closed");
const passed=DATA.claims.filter(c=>c.status==="PASS").length;
document.getElementById("ptotal").textContent=DATA.claims.length;
const pill=document.getElementById("passpill");
pill.textContent=passed+" / "+DATA.claims.length+" PASS";
if(passed<DATA.claims.length) pill.classList.add("bad");
setAudience(null);
</script>
</body>
</html>
"""

# escape the plan-sourced strings; __DATA__ goes last so substituted text is never rescanned
html = (TEMPLATE
        .replace("__LBLOGO__", LB_LOGO)
        .replace("__TITLE__", html_mod.escape(data["title"]))
        .replace("__SUBTITLE__", html_mod.escape(data["concept"]))
        .replace("__DATA__", json.dumps(data).replace("</", "<\\/")))

out = run / "docs" / "map.html"
out.parent.mkdir(parents=True, exist_ok=True)
out.write_text(html)
print(f"wrote {out}")
print(f"{len(audiences)} audiences, {len(objects)} objects, {len(actions)} actions, "
      f"{len(claims)} claims ({sum(1 for c in claims if c['status'] == 'PASS')} PASS)")
