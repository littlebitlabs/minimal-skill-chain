#!/usr/bin/env python3
"""The hand-off collections: what minimal-pitstop ships per dataset, generated chain-side per run.

Reads one run's backend-plan.yaml and definitions/*.yaml and writes, into <run>/docs/collections/:

  <org>.postman_collection.json    Postman v2.1 (Bruno and Insomnia import this format too)
  <org>.postman_environment.json   the variables; every token EMPTY on purpose (same rule as
                                   pitstop: nothing downloadable carries a credential — mint a
                                   token with the collection's own "mint a token" request, or
                                   fill it from your git-ignored .state/)
  <org>.openapi.json               OpenAPI 3.0 of the same REST surface (the MCP folder has no
                                   OpenAPI shape; it is Postman-only)

usage: python3 export-collections.py [run-dir]        # run-dir defaults to .
Needs only python3 + PyYAML. Negative-control definitions (*-unguarded.yaml) are skipped.
"""
import json, pathlib, re, sys

import yaml

run = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
plan = yaml.safe_load((run / "backend-plan.yaml").read_text())

org, proj = plan["org"], plan["project"]
agent_proj = plan.get("agent_project") or {}
agent = plan.get("agent") or {}
space, db = plan["space"], proj["database"]
port, mcp_port = plan["stack"]["minimal_port"], plan["stack"]["mcp_port"]
abbr = {proj["id"]: proj["abbreviation"]}
if agent_proj:
    abbr[agent_proj["id"]] = agent_proj["abbreviation"]

# ---- the definitions: uri -> method, version, project, input params (?:name in the SQL) ----
defs = {}
for f in sorted((run / "definitions").glob("*.yaml")):
    if f.stem.endswith("-unguarded"):
        continue  # negative controls: registered only during the experiment, deleted after
    text = f.read_text()
    d = yaml.safe_load(text)
    http = d["http"]
    params = list(dict.fromkeys(re.findall(r"\?:(\w+)", text)))
    defs[http["uri"]] = {
        "method": http.get("method", "post").upper(),
        "version": str(http.get("version", "1")),
        "project": d["identifiers"]["project_id"],
        "permission": d.get("permission") or [],
        "params": params,
    }

AUTO = "/minimal/api/rest/auto/v1/{o}/{p}/pg/{db}/{obj}"
REST = "/minimal/api/rest/v1/{o}/{p}/{uri}"
SYS = "/minimal/system/api/v1"


def five(user, roles, project_id):
    return [
        {"key": "X-Org-Id", "value": org["id"]},
        {"key": "X-Project-Id", "value": project_id},
        {"key": "X-Space-Id", "value": space},
        {"key": "X-User-Id", "value": user},
        {"key": "X-User-Roles", "value": roles},
        {"key": "Content-Type", "value": "application/json"},
    ]


def url(path, query=()):
    u = {"raw": "{{base_url}}" + path + ("?" + "&".join(f"{k}={v}" for k, v in query) if query else ""),
         "host": ["{{base_url}}"], "path": path.strip("/").split("/")}
    if query:
        u["query"] = [{"key": k, "value": str(v)} for k, v in query]
    return u


def request(name, method, u, headers, body=None, desc=""):
    r = {"method": method, "header": headers, "url": u}
    if body is not None:
        r["body"] = {"mode": "raw", "raw": json.dumps(body, indent=2),
                     "options": {"raw": {"language": "json"}}}
    if desc:
        r["description"] = desc
    return {"name": name, "request": r}


items = []

# ---- folder: a token instead of the five headers --------------------------------------------
first_aud = plan["audiences"][0]
mint_user, mint_role = first_aud["users"][0], first_aud["role"]
items.append({
    "name": "tokens",
    "description": "A token is minted by its OWNER (the five headers say who), then replaces all "
                   "five. The environment's {{token}} is empty on purpose: run the mint request "
                   "and paste access_token from the answer.",
    "item": [
        request(f"mint a read-only token ({mint_user})", "POST", url(SYS + "/access/token"),
                five(mint_user, mint_role, proj["id"]),
                {"name": f"{mint_user}-app", "description": f"{mint_user}, via the collection",
                 "roles": mint_role, "key_type": "-r--", "token_type": "user", "expires_in_days": 7}),
        request("read with the token only", "GET",
                url(AUTO.format(o=org["abbreviation"], p=proj["abbreviation"], db=db,
                                obj=first_aud["reads"][0]["object"]), [("ps", 5), ("pg", 0)]),
                [{"key": "LB-Access-Token", "value": "{{token}}"}]),
    ],
})

# ---- one folder per audience: its reads, then its actions ------------------------------------
openapi_paths = {}
for aud in plan["audiences"]:
    role, user = aud["role"], aud["users"][0]
    if role == agent.get("role"):
        continue  # the agent's door is MCP, not REST: its views' template opens mcp_read only
                  # (0.69.2 baseline), so its whole audience lives in the MCP folder below
    project_id = proj["id"]
    p_abbr = abbr[project_id]
    folder = []
    for rd in aud["reads"]:
        path = AUTO.format(o=org["abbreviation"], p=p_abbr, db=db, obj=rd["object"])
        note = f"{rd['kind']}; rule: {rd['rule'] or 'none'} — {rd['via']}"
        folder.append(request(f"read {rd['object']}", "GET", url(path, [("ps", 5), ("pg", 0)]),
                              five(user, role, project_id), desc=note))
        openapi_paths.setdefault(path, {})["get"] = {
            "summary": f"read {rd['object']} (audience: {role})", "description": note,
            "parameters": [
                {"name": "ps", "in": "query", "schema": {"type": "integer"}, "description": "page size"},
                {"name": "pg", "in": "query", "schema": {"type": "integer"}, "description": "page number"},
            ] + [{"name": h["key"], "in": "header", "schema": {"type": "string"},
                  "example": h["value"]} for h in five(user, role, project_id)[:-1]],
            "responses": {"200": {"description": "rows"}},
        }
    for act in plan.get("actions") or []:
        if act["caller"] != role:
            continue
        d = defs.get(act["uri"])
        if not d or role == agent.get("role"):
            continue  # the agent's action goes over MCP (below)
        path = REST.format(o=org["abbreviation"], p=abbr[d["project"]], uri=act["uri"])
        body = {p: 1 for p in d["params"]}
        desc = f"action '{act['name']}' — all-or-nothing definition; identity from X-User-Id, " \
               f"never the body. Guards: " + "; ".join(act.get("guards") or [])
        folder.append(request(f"action: {act['name']}", d["method"],
                              url(path, [("version", d["version"])]),
                              five(user, role, project_id), body, desc))
        openapi_paths.setdefault(path, {})[d["method"].lower()] = {
            "summary": f"{act['name']} (caller: {role})", "description": desc,
            "parameters": [{"name": "version", "in": "query", "required": True,
                            "schema": {"type": "string"}, "example": d["version"]}],
            "requestBody": {"content": {"application/json": {"schema": {
                "type": "object", "properties": {p: {"example": 1} for p in d["params"]}}}}},
            "responses": {"200": {"description": "the definition's answer"},
                          "424": {"description": "a step failed; everything rolled back"}},
        }
    items.append({"name": f"audience: {role} ({', '.join(aud['users'])})", "item": folder})

# ---- the agent channel: MCP (JSON-RPC), token in LB-Access-Token ------------------------------
if agent:
    a_uri = next((a["uri"] for a in plan.get("actions") or [] if a["name"] == agent.get("action")), None)
    d = defs.get(a_uri) if a_uri else None
    mcp_hdr = [{"key": "LB-Access-Token", "value": "{{agent_token}}"},
               {"key": "Accept", "value": "application/json, text/event-stream"},
               {"key": "Content-Type", "value": "application/json"}]

    def rpc(tool, args):
        return {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                "params": {"name": tool, "arguments": args}}

    folder = [request("health (no credential)", "GET",
                      {"raw": "{{mcp_base}}/minimal/mcp/ops/v1/health", "host": ["{{mcp_base}}"],
                       "path": ["minimal", "mcp", "ops", "v1", "health"]}, [])]
    for v in agent.get("views") or []:
        folder.append(request(f"auto_read_rows ({v})", "POST",
                              {"raw": "{{mcp_base}}/minimal/mcp/rpc/v1", "host": ["{{mcp_base}}"],
                               "path": ["minimal", "mcp", "rpc", "v1"]}, mcp_hdr,
                              rpc("auto_read_rows", {"type": "pg", "schema": db, "table": v,
                                                     "page_size": 5, "page_number": 0})))
    if d:
        folder.append(request(f"call_api ({agent['action']})", "POST",
                              {"raw": "{{mcp_base}}/minimal/mcp/rpc/v1", "host": ["{{mcp_base}}"],
                               "path": ["minimal", "mcp", "rpc", "v1"]}, mcp_hdr,
                              rpc("call_api", {"uri": f"{org['abbreviation']}/{abbr[d['project']]}/{a_uri}",
                                               "method": d["method"].lower(), "version": d["version"],
                                               "body": {p: 1 for p in d["params"]}}),
                              desc=f"the ONE governed action. {agent.get('job', '')}"))
    items.append({"name": f"agent over MCP: {agent.get('role')}",
                  "description": "The agent channel is JSON-RPC on the MCP port; the token is an "
                                 "mcp-type token whose key_type gates each tool's verb. "
                                 "{{agent_token}} is empty on purpose.", "item": folder})

# ---- write the three files --------------------------------------------------------------------
out = run / "docs" / "collections"
out.mkdir(parents=True, exist_ok=True)
name = org["id"]

collection = {
    "info": {"name": f"{org['name']} — chain-built backend on Minimal",
             "description": f"Generated from backend-plan.yaml and definitions/ by "
                            f"export-collections.py. Concept: {plan['concept'].strip()} "
                            f"Credential-free: fill the environment's token variables yourself. "
                            f"WARNING (README): Core-direct has no identity layer — the X-User-* "
                            f"headers are whatever the caller writes; do not expose this surface "
                            f"to untrusted callers without an identity gateway.",
             "schema": "https://schema.getpostman.com/json/collection/v2.1.0/collection.json"},
    "item": items,
}
env = {
    "name": f"{org['name']} — local stack",
    "_postman_variable_scope": "environment",
    "values": [
        {"key": "base_url", "value": f"http://127.0.0.1:{port}", "enabled": True},
        {"key": "mcp_base", "value": f"http://127.0.0.1:{mcp_port}", "enabled": True},
        {"key": "token", "value": "", "enabled": True},
        {"key": "agent_token", "value": "", "enabled": True},
    ],
}
openapi = {
    "openapi": "3.0.3",
    "info": {"title": collection["info"]["name"], "version": (run / ".." / ".." / "VERSION").resolve().read_text().strip()
             if (run / ".." / ".." / "VERSION").resolve().exists() else "0",
             "description": collection["info"]["description"] + " The MCP agent channel is "
                            "JSON-RPC, not REST; it is in the Postman collection only."},
    "servers": [{"url": f"http://127.0.0.1:{port}"}],
    "components": {"securitySchemes": {"LBAccessToken": {
        "type": "apiKey", "in": "header", "name": "LB-Access-Token"}}},
    "paths": openapi_paths,
}

for fname, doc in [(f"{name}.postman_collection.json", collection),
                   (f"{name}.postman_environment.json", env),
                   (f"{name}.openapi.json", openapi)]:
    (out / fname).write_text(json.dumps(doc, indent=2) + "\n")
    print(f"wrote {out / fname}")
print(f"{len(items)} folders, {sum(len(i.get('item', [])) for i in items)} requests, "
      f"{len(openapi_paths)} OpenAPI paths")
