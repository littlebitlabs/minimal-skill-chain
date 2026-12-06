-- The two app-side logins (chain step "model"; the agent's logins live in db/agent.sql).
--   lib_api  the lending project registers this: SELECT only on what is served - the books catalogue now,
--            the three audience views when govern creates them (db/views.sql grants those). The people,
--            copy, loan and reminder tables are never granted, so they are never served (412).
--   lib_app  the login the app's definitions run with: exactly what loans/borrow and loans/return touch.
--            SELECT is needed on every table a RETURNING reads. No deletes, no member reads beyond the FK,
--            nothing on reminders.
-- Passwords are set by scripts/02-model.sh (CREATE/ALTER ROLE ... PASSWORD); never stored here.

GRANT SELECT ON books TO lib_api;

GRANT SELECT ON copies, loans, librarians TO lib_app;
GRANT UPDATE ON copies, loans TO lib_app;
GRANT INSERT ON loans TO lib_app;
GRANT USAGE ON SEQUENCE loans_id_seq TO lib_app;
