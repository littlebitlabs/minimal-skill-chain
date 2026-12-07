#!/usr/bin/env python3
"""The app's tiny web server. DEVELOPMENT ONLY: there are no passwords, the browser says who it is.

It serves the pages and forwards two kinds of calls to Minimal: reads of this app's objects and calls to its
actions. Nothing else gets through (no system API, no admin or builder role). In production an identity
provider and a gateway set the identity headers instead - see "Going to production" in the repository README.

    python3 app/server.py            then open http://127.0.0.1:15147
"""
import http.server
import os
import re
import urllib.error
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
CORE = os.environ.get("CORE_URL", "http://127.0.0.1:15145")
PORT = int(os.environ.get("APP_PORT", "15147"))
FILES = {"/": "index.html", "/style.css": "style.css", "/config.js": "config.js", "/ui.js": "ui.js",
         "/customer.js": "customer.js", "/provider.js": "provider.js", "/operator.js": "operator.js",
         "/app.js": "app.js"}
TYPES = {".html": "text/html", ".css": "text/css", ".js": "text/javascript"}
API = re.compile(r"^/minimal/api/rest/(auto/v1/iron/mkt/pg/ironing/[a-z_]+|v1/iron/mkt/[a-z-]+/[a-z-]+)$")
ROLES = {"customer", "provider", "operator"}
HOSTS = {"127.0.0.1:%d" % PORT, "localhost:%d" % PORT}


class App(http.server.BaseHTTPRequestHandler):
    def send(self, status, body, kind="application/json"):
        self.send_response(status)
        self.send_header("Content-Type", kind + "; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Content-Security-Policy", "default-src 'self'")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = self.path.split("?")[0]
        if self.headers.get("Host") not in HOSTS:
            return self.send(403, b"{}")
        if path in FILES:
            f = HERE / FILES[path]
            return self.send(200, f.read_bytes(), TYPES[f.suffix])
        self.forward("GET")

    def do_POST(self):
        if self.headers.get("Host") not in HOSTS:
            return self.send(403, b"{}")
        self.forward("POST")

    def forward(self, method):
        user, role = self.headers.get("X-User-Id"), self.headers.get("X-User-Roles")
        if not API.match(self.path.split("?")[0]) or role not in ROLES or not user:
            return self.send(404, b'{"message": "not part of this app"}')
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0)) if method == "POST" else None
        call = urllib.request.Request(CORE + self.path, body, method=method, headers={
            "X-Org-Id": "ironing", "X-Project-Id": "marketplace", "X-Space-Id": "dev",
            "X-User-Id": user, "X-User-Roles": role, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(call, timeout=30) as r:
                self.send(r.status, r.read())
        except urllib.error.HTTPError as e:
            self.send(e.code, e.read())
        except OSError:
            self.send(502, b'{"message": "Minimal is not reachable"}')

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    print("Ironing app on http://127.0.0.1:%d  (Minimal at %s)" % (PORT, CORE))
    http.server.ThreadingHTTPServer(("127.0.0.1", PORT), App).serve_forever()
