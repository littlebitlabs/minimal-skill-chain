#!/usr/bin/env bash
# Put the sample data back (rows only: the projects, rules and actions stay). For demos and screenshots.
TRANSCRIPT=off
. "$(dirname "$0")/lib.sh"
{ echo "TRUNCATE settings, customers, providers, orders, payments, reminders RESTART IDENTITY CASCADE;"; cat "$ROOT/db/seed.sql"; } | sql "$DB"
echo "sample data is back"
