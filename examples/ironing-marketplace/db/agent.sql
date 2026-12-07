-- The AI reminder agent's world. Minimal's rules are not what bounds an agent: its database login is.
--   iron_agent_read  sees overdue orders and recorded reminders, through two views with no customer data
--   iron_agent_act   the remind action's login: it can write ONE reminder for an OVERDUE order, nothing else
-- Run once by the database owner, after both logins exist (scripts/06-agents.sh).
CREATE OR REPLACE VIEW agent_overdue_orders AS
SELECT o.id, o.provider_id, o.status, o.due_at,
       round((extract(epoch FROM now() - o.due_at) / 3600)::numeric, 1) AS hours_overdue,
       EXISTS (SELECT 1 FROM reminders r WHERE r.order_id = o.id) AS reminded
FROM orders o
CROSS JOIN settings s
WHERE o.status IN ('accepted', 'picked_up', 'pressed')
  AND o.due_at + make_interval(mins => s.reminder_grace_minutes) < now();
CREATE OR REPLACE VIEW agent_reminders AS
SELECT id, order_id, recorded_by, recorded_at FROM reminders;
GRANT SELECT ON agent_overdue_orders, agent_reminders TO iron_agent_read;

GRANT SELECT (id, status, due_at) ON orders TO iron_agent_act;
GRANT SELECT (reminder_grace_minutes) ON settings TO iron_agent_act;
GRANT SELECT ON reminders TO iron_agent_act;
GRANT INSERT (order_id, recorded_by) ON reminders TO iron_agent_act;

-- A grant names tables, not rows. Row security keeps this login to the orders it may remind: overdue and
-- undelivered. Every other login still sees whatever its grants allow.
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS orders_visible ON orders;
CREATE POLICY orders_visible ON orders
  USING (current_user <> 'iron_agent_act' OR (status IN ('accepted', 'picked_up', 'pressed')
         AND due_at + (SELECT make_interval(mins => reminder_grace_minutes) FROM settings) < now()));

-- A grant cannot limit a value, so a trigger does. It applies to iron_agent_act and to nobody else.
-- The search_path is pinned and the tables are schema-qualified: a temporary table cannot stand in.
CREATE OR REPLACE FUNCTION limit_agent_reminders() RETURNS trigger LANGUAGE plpgsql
  SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
  IF session_user = 'iron_agent_act' THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.orders o, public.settings s
      WHERE o.id = NEW.order_id AND o.status IN ('accepted', 'picked_up', 'pressed')
        AND o.due_at + make_interval(mins => s.reminder_grace_minutes) < now()) THEN
      RAISE EXCEPTION 'a reminder is only for an overdue, undelivered order';
    END IF;
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_reminder_overdue_only ON public.reminders;
CREATE TRIGGER trg_reminder_overdue_only BEFORE INSERT ON public.reminders
  FOR EACH ROW EXECUTE FUNCTION limit_agent_reminders();
