#!/usr/bin/env python3
"""Callers act on the same record at the same instant: exactly one wins.

  race.py [buy] [ROUNDS]     ROUNDS rounds of two fans (ana, ben) buying one fresh seat, then 3 rounds of
                             three fans (ana, ben, cy); default 10
  race.py refund [ROUNDS]    ROUNDS rounds of two callers (cara, cora, as the builder's role admin)
                             refunding one fresh paid order, through the refund definition in the care project

Buy, each round: a fresh open seat on event 1, every racer opens a connection and waits at a barrier, then
they all send orders/buy together. A round passes when exactly one call answered 201, the seat is sold, and
exactly one order and one charge exist for it.
Refund, each round: a fresh paid order on event 3 (its own sold seat), two refunds of 500 sent together. A
round passes when exactly one call answered 201, exactly one refund payment exists, and the order is refunded.
Environment: BUY_URI (the definition to race, default orders/buy), REFUND_URI (default orders/refund),
MINIMAL_PORT (default 3045), STACK (compose project, default tixc-core), COMPOSE_DIR (where docker compose runs).
Standard library only. Prints one line per call; exits 1 if any round did not have exactly one winner.
"""
import http.client
import json
import os
import random
import re
import subprocess
import sys
import threading
import time

TAG = "%d" % random.randrange(10 ** 9)   # unique per invocation: seat names never collide with an earlier race

PORT = int(os.environ.get("MINIMAL_PORT", "3045"))
STACK = os.environ.get("STACK", "tixc-core")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMPOSE_DIR = os.environ.get("COMPOSE_DIR", os.path.join(ROOT, "minimal-setup", "compose"))
BUY = "/minimal/api/rest/v1/tix/box/%s?version=1" % os.environ.get("BUY_URI", "orders/buy")
REFUND = "/minimal/api/rest/v1/tix/care/%s?version=1" % os.environ.get("REFUND_URI", "orders/refund")   # the refund lives in the agent's project


def headers(user, role, project="box"):
    return {"X-Org-Id": "tix", "X-Project-Id": project, "X-Space-Id": "dev", "X-User-Id": user,
            "X-User-Roles": role, "Content-Type": "application/json"}


def psql(sql):
    out = subprocess.run(["docker", "compose", "-p", STACK, "exec", "-T", "postgres", "psql", "-U", "postgres", "-d", "tickets", "-Atc", sql],
                         cwd=COMPOSE_DIR, capture_output=True, text=True, check=True)
    return out.stdout.strip()


def tap(fan, body, barrier, results, path, role="fan", project="box"):
    conn = http.client.HTTPConnection("127.0.0.1", PORT, timeout=60)
    conn.connect()
    barrier.wait()                                   # every racer is connected: send together
    t0 = time.perf_counter()
    conn.request("POST", path, json.dumps(body), headers(fan, role, project))
    r = conn.getresponse()
    results[fan] = (r.status, r.read().decode(), t0, time.perf_counter())


def reason(body):
    """The loser's answer: the message the check step stopped the call with."""
    try:
        details = json.loads(body).get("details", "")
    except ValueError:
        return body[:80]
    found = re.search(r"check\.lua:\d+: ([^\n]+)", details)
    return found.group(1) if found else details[:80]


def buy_round(racers, number):
    seat_no = "R%s-%d" % (TAG, number)
    seat_id = int(psql("INSERT INTO seats (event_id, seat_no, state) VALUES (1, '%s', 'open') RETURNING id" % seat_no).splitlines()[0])
    barrier, results = threading.Barrier(len(racers)), {}
    body = {"event_id": 1, "seat_no": seat_no}
    threads = [threading.Thread(target=tap, args=(f, body, barrier, results, BUY)) for f in racers]
    [t.start() for t in threads]
    [t.join() for t in threads]
    first = min(v[2] for v in results.values())
    winners = [f for f in racers if results[f][0] == 201]
    print("round %d, seat %s (id %d), %d fans" % (number, seat_no, seat_id, len(racers)))
    for f in racers:
        code, body_, t0, t1 = results[f]
        what = ("order %s" % json.loads(body_)[0]["order_id"]) if code == 201 else reason(body_)
        print("   %-5s sent +%.2f ms  answered +%.0f ms  %d  %s" % (f, (t0 - first) * 1000, (t1 - first) * 1000, code, what))
    state = psql("SELECT state FROM seats WHERE id = %d" % seat_id)
    orders = psql("SELECT count(*) FROM orders WHERE seat_id = %d" % seat_id)
    charges = psql("SELECT count(*) FROM payments p JOIN orders o ON o.id = p.order_id WHERE o.seat_id = %d AND p.kind = 'charge'" % seat_id)
    owner = psql("SELECT coalesce(string_agg(fan_id, ','), '-') FROM orders WHERE seat_id = %d" % seat_id)
    ok = len(winners) == 1 and state == "sold" and orders == "1" and charges == "1" and owner == winners[0]
    print("   -> %s: winners %s, seat %s, orders for the seat %s (fan %s), charges %s" % ("ok" if ok else "not ok", winners, state, orders, owner, charges))
    return ok


def refund_round(number):
    # a fresh paid order on event 3: its own sold seat, made as the database owner, like the seed
    order_id = int(psql("WITH s AS (INSERT INTO seats (event_id, seat_no, state) VALUES (3, 'RF%s-%d', 'sold') RETURNING id) "
                        "INSERT INTO orders (event_id, seat_id, fan_id, status, amount_cents) "
                        "SELECT 3, id, 'ana', 'paid', 1500 FROM s RETURNING id" % (TAG, number)).splitlines()[0])
    racers = ["cara", "cora"]
    barrier, results = threading.Barrier(len(racers)), {}
    body = {"order_id": order_id, "amount_cents": 500}
    threads = [threading.Thread(target=tap, args=(u, body, barrier, results, REFUND, "admin", "care")) for u in racers]
    [t.start() for t in threads]
    [t.join() for t in threads]
    first = min(v[2] for v in results.values())
    winners = [u for u in racers if results[u][0] == 201]
    print("round %d, order %d, two callers refund 500" % (number, order_id))
    for u in racers:
        code, body_, t0, t1 = results[u]
        what = ("payment %s" % json.loads(body_)[0]["payment_id"]) if code == 201 else reason(body_)
        print("   %-5s sent +%.2f ms  answered +%.0f ms  %d  %s" % (u, (t0 - first) * 1000, (t1 - first) * 1000, code, what))
    refunds = psql("SELECT count(*) FROM payments WHERE order_id = %d AND kind = 'refund'" % order_id)
    status = psql("SELECT status FROM orders WHERE id = %d" % order_id)
    ok = len(winners) == 1 and refunds == "1" and status == "refunded"
    print("   -> %s: winners %s, refund payments for the order %s, order %s" % ("ok" if ok else "not ok", winners, refunds, status))
    return ok


def main():
    args = sys.argv[1:]
    mode = args.pop(0) if args and args[0] in ("buy", "refund") else "buy"
    rounds = int(args[0]) if args else 10
    if mode == "refund":
        results = [refund_round(i) for i in range(1, rounds + 1)]
        good = sum(results)
        print("%d of %d rounds had exactly one winner (two callers refunding one order)" % (good, len(results)))
        return 0 if good == len(results) else 1
    results = [buy_round(["ana", "ben"], i) for i in range(1, rounds + 1)]
    results += [buy_round(["ana", "ben", "cy"], rounds + i) for i in range(1, 4)]
    good = sum(results)
    print("%d of %d rounds had exactly one winner (%d rounds of two fans, 3 of three)" % (good, len(results), rounds))
    return 0 if good == len(results) else 1


if __name__ == "__main__":
    sys.exit(main())
