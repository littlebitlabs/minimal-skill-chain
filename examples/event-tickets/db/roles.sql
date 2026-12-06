-- The two app-side logins (chain step "model"; the agent's logins live in db/agent.sql).
--   box_api  the box project registers this: SELECT only on what is served - the events catalogue now,
--            the four audience views when govern creates them (db/views.sql grants those). The people and
--            order tables are never granted, so they are never served (412).
--   box_app  the login the app's definitions run with: exactly what orders/buy and scans/record touch.
--            SELECT is needed on every table a RETURNING reads. No deletes, no payment updates, no notes.
-- Passwords are set by scripts/02-model.sh (CREATE/ALTER ROLE ... PASSWORD); never stored here.

GRANT SELECT ON events TO box_api;

GRANT SELECT ON events, seats, orders, staff_events, payments, scans TO box_app;
GRANT UPDATE ON seats, orders TO box_app;
GRANT INSERT ON orders, payments, scans TO box_app;
GRANT USAGE ON SEQUENCE orders_id_seq, payments_id_seq, scans_id_seq TO box_app;
