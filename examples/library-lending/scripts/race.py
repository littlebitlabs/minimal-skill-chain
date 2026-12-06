#!/usr/bin/env python3
"""Callers act on the same record at the same instant: exactly one wins.

  race.py [borrow] [ROUNDS]  ROUNDS rounds of two members (mia, max) borrowing one fresh copy, then 3 rounds
                             of three members (mia, max, mo); default 10
  race.py remind [ROUNDS]    ROUNDS rounds of two callers (rea, ria, as the builder role) recording a
                             reminder for one fresh overdue loan, through the remind definition in the
                             reminders project; default 10

Borrow, each round: a fresh available copy of book 1 at central, every racer opens a connection and waits at
a barrier, then they all send loans/borrow together. A round passes when exactly one call answered 201, the
copy is out, and exactly one loan exists for it, owned by the winner.
Remind, each round: a fresh overdue loan (its own copy, made as the database owner, like the seed), two
reminders sent together. A round passes when exactly one call answered 201 and exactly one reminder exists.
Environment: BORROW_URI (the definition to race, default loans/borrow), REMIND_URI (default reminders/record),
MINIMAL_PORT (default 15045), STACK (compose project, default mskc-core), COMPOSE_DIR (where docker compose runs).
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

TAG = "%d" % random.randrange(10 ** 9)   # unique per invocation

PORT = int(os.environ.get("MINIMAL_PORT", "15045"))
STACK = os.environ.get("STACK", "mskc-core")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMPOSE_DIR = os.environ.get("COMPOSE_DIR", os.path.join(ROOT, "minimal-setup", "compose"))
BORROW = "/minimal/api/rest/v1/lib/lend/%s?version=1" % os.environ.get("BORROW_URI", "loans/borrow")
REMIND = "/minimal/api/rest/v1/lib/rmd/%s?version=1" % os.environ.get("REMIND_URI", "reminders/record")   # the reminder lives in the agent's project


def headers(user, role, project="lending"):
    return {"X-Org-Id": "library", "X-Project-Id": project, "X-Space-Id": "dev", "X-User-Id": user,
            "X-User-Roles": role, "Content-Type": "application/json"}


def psql(sql):
    out = subprocess.run(["docker", "compose", "-p", STACK, "exec", "-T", "postgres", "psql", "-U", "postgres", "-d", "library", "-Atc", sql],
                         cwd=COMPOSE_DIR, capture_output=True, text=True, check=True)
    return out.stdout.strip()


def tap(user, body, barrier, results, path, role="member", project="lending"):
    conn = http.client.HTTPConnection("127.0.0.1", PORT, timeout=60)
    conn.connect()
    barrier.wait()                                   # every racer is connected: send together
    t0 = time.perf_counter()
    conn.request("POST", path, json.dumps(body), headers(user, role, project))
    r = conn.getresponse()
    results[user] = (r.status, r.read().decode(), t0, time.perf_counter())


def reason(body):
    """The loser's answer: the message the check step stopped the call with."""
    try:
        details = json.loads(body).get("details", "")
    except ValueError:
        return body[:80]
    found = re.search(r"check\.lua:\d+: ([^\n]+)", details)
    return found.group(1) if found else details[:80]


def borrow_round(racers, number):
    copy_id = int(psql("INSERT INTO copies (book_id, branch_id, status) VALUES (1, 'central', 'available') RETURNING id").splitlines()[0])
    barrier, results = threading.Barrier(len(racers)), {}
    body = {"copy_id": copy_id}
    threads = [threading.Thread(target=tap, args=(m, body, barrier, results, BORROW)) for m in racers]
    [t.start() for t in threads]
    [t.join() for t in threads]
    first = min(v[2] for v in results.values())
    winners = [m for m in racers if results[m][0] == 201]
    print("round %d, copy %d, %d members" % (number, copy_id, len(racers)))
    for m in racers:
        code, body_, t0, t1 = results[m]
        what = ("loan %s" % json.loads(body_)[0]["loan_id"]) if code == 201 else reason(body_)
        print("   %-4s sent +%.2f ms  answered +%.0f ms  %d  %s" % (m, (t0 - first) * 1000, (t1 - first) * 1000, code, what))
    status = psql("SELECT status FROM copies WHERE id = %d" % copy_id)
    loans = psql("SELECT count(*) FROM loans WHERE copy_id = %d" % copy_id)
    owner = psql("SELECT coalesce(string_agg(member_id, ','), '-') FROM loans WHERE copy_id = %d" % copy_id)
    ok = len(winners) == 1 and status == "out" and loans == "1" and owner == winners[0]
    print("   -> %s: winners %s, copy %s, loans for the copy %s (member %s)" % ("ok" if ok else "not ok", winners, status, loans, owner))
    return ok


def remind_round(number):
    # a fresh overdue loan on its own copy, made as the database owner, like the seed
    loan_id = int(psql("WITH c AS (INSERT INTO copies (book_id, branch_id, status) VALUES (1, 'central', 'out') RETURNING id) "
                       "INSERT INTO loans (copy_id, member_id, borrowed_at, due_date, status) "
                       "SELECT id, 'mia', now() - interval '20 days', now() - interval '5 days', 'out' FROM c RETURNING id").splitlines()[0])
    racers = ["rea", "ria"]
    barrier, results = threading.Barrier(len(racers)), {}
    body = {"loan_id": loan_id}
    threads = [threading.Thread(target=tap, args=(u, body, barrier, results, REMIND, "builder", "reminders")) for u in racers]
    [t.start() for t in threads]
    [t.join() for t in threads]
    first = min(v[2] for v in results.values())
    winners = [u for u in racers if results[u][0] == 201]
    print("round %d, loan %d, two callers record a reminder" % (number, loan_id))
    for u in racers:
        code, body_, t0, t1 = results[u]
        what = ("reminder %s" % json.loads(body_)[0]["reminder_id"]) if code == 201 else reason(body_)
        print("   %-4s sent +%.2f ms  answered +%.0f ms  %d  %s" % (u, (t0 - first) * 1000, (t1 - first) * 1000, code, what))
    reminders = psql("SELECT count(*) FROM reminders WHERE loan_id = %d" % loan_id)
    ok = len(winners) == 1 and reminders == "1"
    print("   -> %s: winners %s, reminders for the loan %s" % ("ok" if ok else "not ok", winners, reminders))
    return ok


def main():
    args = sys.argv[1:]
    mode = args.pop(0) if args and args[0] in ("borrow", "remind") else "borrow"
    rounds = int(args[0]) if args else 10
    if mode == "remind":
        results = [remind_round(i) for i in range(1, rounds + 1)]
        good = sum(results)
        print("%d of %d rounds had exactly one winner (two callers reminding one loan)" % (good, len(results)))
        return 0 if good == len(results) else 1
    results = [borrow_round(["mia", "max"], i) for i in range(1, rounds + 1)]
    results += [borrow_round(["mia", "max", "mo"], rounds + i) for i in range(1, 4)]
    good = sum(results)
    print("%d of %d rounds had exactly one winner (%d rounds of two members, 3 of three)" % (good, len(results), rounds))
    return 0 if good == len(results) else 1


if __name__ == "__main__":
    sys.exit(main())
