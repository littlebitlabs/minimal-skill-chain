-- The AI care agent's world (chain step "agent"): three read-only views for the login its project registers,
-- and a second login for the refund definition whose limits the DATABASE keeps, whatever the YAML says.
--
-- Why this exists: an agent that talks MCP is recorded in a session, and recording needs its role in the
-- project's write list. A role in that list can also change that project's rules over MCP (open its own
-- verbs, give itself a template), and read a definition's database login (export_definition). So Minimal's
-- rules are not what bounds an agent in this version: its database login is. Run once, by the database
-- owner, after agent_care and agent_refund exist (scripts/06-agents.sh).
--
--   agent_care     reads events, orders and payments through three views; can change nothing
--   agent_refund   the login of the refund definition: it can claim a PAID order (mark it refunded) and
--                  write that order's refund, of at most 2000 cents and no more than the order; nothing else
--                  (the triggers below keep that for this login only)

CREATE OR REPLACE VIEW agent_events AS
  SELECT id, organiser_id, name, venue, starts_at, price_cents FROM events;
CREATE OR REPLACE VIEW agent_orders AS
  SELECT id, event_id, seat_id, fan_id, status, amount_cents, created_at FROM orders;
CREATE OR REPLACE VIEW agent_payments AS
  SELECT id, order_id, kind, amount_cents, created_at FROM payments;
GRANT SELECT ON agent_events, agent_orders, agent_payments TO agent_care;

GRANT SELECT ON orders, payments TO agent_refund;
GRANT UPDATE (status) ON orders TO agent_refund;
GRANT INSERT (order_id, kind, amount_cents) ON payments TO agent_refund;
GRANT USAGE ON SEQUENCE payments_id_seq TO agent_refund;

-- A grant cannot limit a value, so triggers do. They apply to the login agent_refund and to nobody else.
-- Each function pins its search_path (pg_temp last) and names its tables with the schema: otherwise a
-- temporary table named orders, which any login may create, would be read in place of the real one
-- (db/agent.sql is checked for exactly that by scripts/06-agents.sh).
--   orders:    the login may only change a PAID order to REFUNDED
--   payments:  the login may only write a refund, of at most 2000 cents and no more than the order, and only
--              for an order that was claimed (status refunded) first; the unique index in db/guards.sql
--              allows one refund per order
-- What the login can still do is what a refund is: claim a paid order and write its refund. It is not
-- limited in HOW MANY orders it refunds, only in what each refund may be.
CREATE OR REPLACE FUNCTION limit_agent_refund_orders() RETURNS trigger LANGUAGE plpgsql
  SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
  IF session_user = 'agent_refund' AND NOT (OLD.status = 'paid' AND NEW.status = 'refunded') THEN
    RAISE EXCEPTION 'the refund login may only change a paid order to refunded';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS orders_limit_agent_refund ON public.orders;
CREATE TRIGGER orders_limit_agent_refund BEFORE UPDATE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION limit_agent_refund_orders();

CREATE OR REPLACE FUNCTION limit_agent_refund_payments() RETURNS trigger LANGUAGE plpgsql
  SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
  ord public.orders%ROWTYPE;
BEGIN
  IF session_user = 'agent_refund' THEN
    IF NEW.kind <> 'refund' THEN RAISE EXCEPTION 'the refund login may only write refunds'; END IF;
    IF NEW.amount_cents > 2000 THEN RAISE EXCEPTION 'a refund above 2000 cents needs a person'; END IF;
    SELECT * INTO ord FROM public.orders WHERE id = NEW.order_id;
    IF NOT FOUND OR ord.status <> 'refunded' THEN RAISE EXCEPTION 'a refund needs its order claimed first: the order must be refunded'; END IF;
    IF NEW.amount_cents > ord.amount_cents THEN RAISE EXCEPTION 'a refund cannot be more than its order'; END IF;
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS payments_limit_agent_refund ON public.payments;
CREATE TRIGGER payments_limit_agent_refund BEFORE INSERT ON public.payments
  FOR EACH ROW EXECUTE FUNCTION limit_agent_refund_payments();
