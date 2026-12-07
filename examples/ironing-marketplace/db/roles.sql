-- The two app-side logins. Passwords are set by scripts/02-model.sh and never stored here.
--   iron_api  the marketplace project registers this: SELECT only on what is served
--             (three tables now, the four audience views in db/views.sql). Orders, payments and
--             reminders are never granted, so they are never served.
--   iron_app  the people's actions run with this: exactly what those actions touch. No DELETE anywhere,
--             nothing on reminders.
GRANT SELECT ON settings, customers, providers TO iron_api;

GRANT SELECT ON settings, customers, providers, orders, payments TO iron_app;
GRANT INSERT ON customers, providers, orders, payments TO iron_app;
GRANT UPDATE ON settings, customers, providers, orders TO iron_app;
