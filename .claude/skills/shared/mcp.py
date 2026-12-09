#!/usr/bin/env python3
"""A tiny MCP client, standard library only: the JSON-RPC over HTTP that any MCP client sends.

  mcp.py start-session NAME CONTEXT     start a session; its id is saved next to the token file
  mcp.py tools                          every tool with its destructiveHint
  mcp.py call TOOL 'JSON ARGUMENTS'     call one tool and print {"isError": ..., "result": ...}

Environment: MCP_URL (default http://127.0.0.1:3046/minimal/mcp/rpc/v1), MCP_TOKEN_FILE (the access token; default
.state/mcp_token), TRANSCRIPT (a file to append the equivalent curl command and the answer to). Never prints the token.

A refusal at the HTTP level (a 4xx: bad token, key_type, role) comes back like any other refusal, as
{"isError": true, "result": {"http_status": ..., "body": ...}}. A server fault (5xx) or no answer is not a refusal:
the script stops with one readable line.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
URL = os.environ.get("MCP_URL", "http://127.0.0.1:3046/minimal/mcp/rpc/v1")
TOKEN_FILE = os.environ.get("MCP_TOKEN_FILE", os.path.join(ROOT, ".state", "mcp_token"))
SESSION_FILE = TOKEN_FILE + ".session"
TRANSCRIPT = os.environ.get("TRANSCRIPT", "")


def read(path):
    return open(path).read().strip() if os.path.exists(path) else ""


def rpc(method, params=None, session=True):
    body = {"jsonrpc": "2.0", "id": 1, "method": method}
    if params is not None:
        body["params"] = params
    headers = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream", "LB-Access-Token": read(TOKEN_FILE)}
    sid = read(SESSION_FILE)
    if session and sid:
        headers["X-Session-Id"] = sid
    req = urllib.request.Request(URL, json.dumps(body).encode(), headers)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            raw = r.read().decode()
    except urllib.error.HTTPError as e:  # the server answered, with a refusal or a fault
        text = e.read().decode(errors="replace")[:600]
        trace(body, sid if session else "", "%s  %s" % (e.code, text))  # the shape lib.sh's req records: STATUS  BODY
        if e.code >= 500:  # a fault is not a refusal: stop, or a refusal check would pass on a broken server
            sys.exit("MCP answered %s: %s" % (e.code, text))
        return {"jsonrpc": "2.0", "id": 1, "error": {"http_status": e.code, "body": text}}
    except urllib.error.URLError as e:  # nothing answered (stack down, wrong port): not a refusal either
        sys.exit("cannot reach %s: %s" % (URL, e.reason))
    answer = raw
    for line in raw.splitlines():  # the server may answer as a server-sent event
        if line.startswith("data:"):
            answer = line[5:].strip()
            break
    trace(body, sid if session else "", answer)
    return json.loads(answer)


def trace(body, sid, answer):
    if not TRANSCRIPT or TRANSCRIPT == "off":
        return
    port = URL.split("//")[1].split("/")[0]
    shown = URL.replace(port, "127.0.0.1:3046")
    session = " -H 'X-Session-Id: %s'" % sid if sid else ""
    cmd = "curl -s -X POST '%s' -H 'LB-Access-Token: $TOKEN' -H 'Accept: application/json, text/event-stream' -H 'Content-Type: application/json'%s -d '%s'" % (
        shown, session, json.dumps(body))
    answer = answer[:900]
    state = os.path.join(ROOT, ".state")
    names = [n for n in (os.listdir(state) if os.path.isdir(state) else []) if n.endswith(("_password", "_token"))]
    for name in names:  # never write a secret down
        secret = read(os.path.join(state, name))
        if secret:
            label = "$" + name.upper()
            cmd, answer = cmd.replace(secret, label), answer.replace(secret, label)
    # and never trust that list: a secret the answer carries before it reaches .state/ (a fresh token, an
    # exported login) is redacted by shape, in plain and escaped-JSON forms
    redact = re.compile(r'((?:\\?")(?:[a-z_]*(?:access_token|token|password|secret|server_key))(?:\\?")\s*:\s*(?:\\?"))(?:[^"\\]|\\.)*?((?:\\?"))', re.I)
    cmd, answer = redact.sub(r"\1<redacted>\2", cmd), redact.sub(r"\1<redacted>\2", answer)
    with open(TRANSCRIPT, "a") as f:
        f.write("```\n$ %s\n# -> %s\n```\n\n" % (cmd, answer))


def call(tool, arguments):
    out = rpc("tools/call", {"name": tool, "arguments": arguments})
    if "error" in out:
        return {"isError": True, "result": out["error"]}
    res = out.get("result", {})
    text = "\n".join(c.get("text", "") for c in res.get("content", []) if c.get("type") == "text")
    try:
        text = json.loads(text)
    except ValueError:
        pass
    return {"isError": bool(res.get("isError")), "result": text}


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "start-session":
        out = call("start_ai_session", {"name": sys.argv[2], "context": sys.argv[3] if len(sys.argv) > 3 else ""})
        sid = out["result"].get("session_id") if isinstance(out["result"], dict) else None
        if not sid:
            print(json.dumps(out)[:400])
            return 1
        open(SESSION_FILE, "w").write(sid)
        print(json.dumps({"isError": False, "result": {"session_id": sid}}))
        return 0
    if cmd == "tools":
        out = rpc("tools/list")
        if "error" in out:
            print(json.dumps({"isError": True, "result": out["error"]}))
            return 1
        tools = out["result"]["tools"]
        print(json.dumps({"count": len(tools), "tools": {t["name"]: (t.get("annotations") or {}).get("destructiveHint") for t in tools}}))
        return 0
    if cmd == "call":
        print(json.dumps(call(sys.argv[2], json.loads(sys.argv[3]) if len(sys.argv) > 3 else {})))
        return 0
    print(__doc__)
    return 1


if __name__ == "__main__":
    sys.exit(main())
