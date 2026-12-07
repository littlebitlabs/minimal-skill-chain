#!/usr/bin/env python3
"""Many callers act at the same instant: exactly one wins.

  race.py [--uri-suffix -unguarded] MODE...      ten rounds per mode

  accept   five providers accept one request
  limit    one provider, allowed one job, accepts five requests
  request  one customer with one free slot asks for five pickups
  pay      the same provider records cash twice for one order
  remind   two callers record a reminder for one overdue order

Each round makes its own rows (as the database owner), every racer opens a connection and waits at a barrier,
then all send together. A round passes when exactly one call answered 201 AND the database agrees. The race's
own customers, providers and orders are removed at the end. Standard library only.
Environment: MINIMAL_PORT (15145), STACK (msk-ironing), COMPOSE_DIR.
"""
import http.client
import json
import os
import re
import subprocess
import sys
import threading

PORT = int(os.environ.get("MINIMAL_PORT", "15145"))
STACK = os.environ.get("STACK", "msk-ironing")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMPOSE_DIR = os.environ.get("COMPOSE_DIR", os.path.join(ROOT, "..", "..", "minimal-setup", "compose"))
SUFFIX = ""
ROUNDS = 10
RACERS = ["racer%d" % i for i in range(1, 6)]
AT = "10.0, 70.0"   # far from every seeded person


def psql(sql):
    out = subprocess.run(["docker", "compose", "-p", STACK, "exec", "-T", "postgres", "psql", "-v", "ON_ERROR_STOP=1",
                          "-U", "postgres", "-d", "ironing", "-qAtc", sql],
                         cwd=COMPOSE_DIR, capture_output=True, text=True, check=True)
    return out.stdout.strip()


def setup():
    psql("INSERT INTO customers (id, name, phone, address, lat, lng) VALUES ('racecust', 'Race', '-', '-', %s) "
         "ON CONFLICT DO NOTHING" % AT)
    for r in RACERS:
        psql("INSERT INTO providers (id, name, phone, kind, lat, lng, radius_km) VALUES ('%s', 'Race', '-', 'shop', %s, 3) "
             "ON CONFLICT DO NOTHING" % (r, AT))


def clean():
    ids = "SELECT id FROM orders WHERE customer_id = 'racecust'"
    psql("DELETE FROM reminders WHERE order_id IN (%s); DELETE FROM payments WHERE order_id IN (%s); "
         "DELETE FROM orders WHERE customer_id = 'racecust'; DELETE FROM providers WHERE id LIKE 'racer%%'; "
         "DELETE FROM customers WHERE id = 'racecust'" % (ids, ids))


def new_order(state="requested"):
    """A fresh order of the race customer: requested, completed (by racer1) or overdue (racer1's)."""
    cols = "customer_id, piece_count, price_cap, pickup_fee, address, lat, lng"
    vals = "'racecust', 4, 15, 0, '-', %s" % AT
    if state == "completed":
        cols += ", status, provider_id, price_per_piece, picked_up_count, delivered_count, received_count"
        vals += ", 'completed', 'racer1', 10, 4, 4, 4"
    if state == "overdue":
        cols += ", status, provider_id, price_per_piece, due_at"
        vals += ", 'accepted', 'racer1', 10, now() - interval '1 hour'"
    return int(psql("INSERT INTO orders (%s) VALUES (%s) RETURNING id" % (cols, vals)))


def fire(calls, path, role, project):
    """calls: [(user, body)] sent together; returns [(user, status, answer)]."""
    barrier, results = threading.Barrier(len(calls)), [None] * len(calls)

    def one(i, user, body):
        conn = http.client.HTTPConnection("127.0.0.1", PORT, timeout=60)
        conn.connect()
        barrier.wait()                                   # every racer is connected: send together
        conn.request("POST", path, json.dumps(body), {
            "X-Org-Id": "ironing", "X-Project-Id": project, "X-Space-Id": "dev", "X-User-Id": user,
            "X-User-Roles": role, "Content-Type": "application/json"})
        r = conn.getresponse()
        results[i] = (user, r.status, r.read().decode())

    threads = [threading.Thread(target=one, args=(i, u, b)) for i, (u, b) in enumerate(calls)]
    [t.start() for t in threads]
    [t.join() for t in threads]
    return results


def why(answer):
    found = re.search(r"check\.lua:\d+: ([^\n\\\"]+)", answer)
    return found.group(1) if found else answer[:90]


def uri(name, project="mkt"):
    return "/minimal/api/rest/v1/iron/%s/%s%s?version=1" % (project, name, SUFFIX)


# each mode returns (calls, path, role, project, SQL that must answer "1")
def accept():
    o = new_order()
    calls = [(r, {"order_id": o}) for r in RACERS]
    return calls, uri("orders/accept"), "provider", "marketplace", "SELECT count(*) FROM orders WHERE id = %d AND status = 'accepted'" % o


def limit():
    psql("UPDATE orders SET status = 'completed', picked_up_count = 4, delivered_count = 4, received_count = 4 "
         "WHERE provider_id = 'racer1' AND status = 'accepted'; DELETE FROM orders WHERE customer_id = 'racecust' AND status = 'requested'; "
         "UPDATE providers SET max_active_jobs = 1 WHERE id = 'racer1'")
    calls = [("racer1", {"order_id": new_order()}) for _ in range(5)]
    return calls, uri("orders/accept"), "provider", "marketplace", "SELECT count(*) FROM orders WHERE provider_id = 'racer1' AND status = 'accepted'"


def request():
    psql("DELETE FROM orders WHERE customer_id = 'racecust'")
    allowed = int(psql("SELECT max_open_orders_per_customer FROM settings"))
    for _ in range(allowed - 1):
        new_order()
    calls = [("racecust", {"piece_count": 2, "price_cap": 15}) for _ in range(5)]
    check = "SELECT count(*) - %d FROM orders WHERE customer_id = 'racecust'" % (allowed - 1)
    return calls, uri("orders/request"), "customer", "marketplace", check


def pay():
    o = new_order("completed")
    calls = [("racer1", {"order_id": o})] * 2
    return calls, uri("payments/record"), "provider", "marketplace", "SELECT count(*) FROM payments WHERE order_id = %d" % o


def remind():
    o = new_order("overdue")
    calls = [("rea", {"order_id": o}), ("ria", {"order_id": o})]
    return calls, uri("reminders/record", "rmd"), "builder", "reminders", "SELECT count(*) FROM reminders WHERE order_id = %d" % o


def run(mode):
    good = 0
    for n in range(1, ROUNDS + 1):
        calls, path, role, project, check = {"accept": accept, "limit": limit, "request": request,
                                             "pay": pay, "remind": remind}[mode]()
        results = fire(calls, path, role, project)
        winners = sum(status == 201 for _, status, _ in results)
        in_db = psql(check)
        ok = winners == 1 and in_db == "1"
        good += ok
        print("%s round %d" % (mode, n))
        for user, status, answer in results:
            print("   %-8s %d  %s" % (user, status, "won" if status == 201 else why(answer)))
        print("   -> %s: calls that won %d, rows in the database %s" % ("ok" if ok else "not ok", winners, in_db))
    print("%s: %d of %d rounds had exactly one winner" % (mode, good, ROUNDS))
    return good == ROUNDS


def main():
    global SUFFIX
    modes = sys.argv[1:]
    if modes[:1] == ["--uri-suffix"]:
        SUFFIX, modes = modes[1], modes[2:]
    setup()
    try:
        return 0 if all([run(m) for m in modes]) else 1
    finally:
        clean()


if __name__ == "__main__":
    sys.exit(main())
