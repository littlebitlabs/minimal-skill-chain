-- The AI reminder agent's world (chain step "agent"): two read-only views for the login its project
-- registers, and a second login for the remind definition whose limits the DATABASE keeps, whatever the
-- YAML says.
--
-- Why this exists: an agent that talks MCP holds a role in its project's write list (that is what lets its
-- calls be recorded), and a role in that list can also change that project's rules over MCP (open its own
-- verbs, give itself a template), and read a definition's database login (export_definition). So Minimal's
-- rules are not what bounds an agent: its database login is. Run once, by the database owner, after
-- lib_agent_read and lib_agent_act exist (scripts/06-agents.sh).
--
--   lib_agent_read  reads overdue loans and recorded reminders through two views; can change nothing
--   lib_agent_act   the login of the remind definition: it can write ONE reminder for an OVERDUE open loan
--                   and nothing else (the trigger below keeps that for this login only; the unique index
--                   uq_reminder_per_loan in db/schema.sql keeps "one per loan" for every login)

CREATE OR REPLACE VIEW agent_overdue_loans AS
  SELECT l.id, l.copy_id, l.member_id, l.due_date,
         (now()::date - l.due_date::date) AS days_overdue
  FROM loans l
  WHERE l.status = 'out' AND l.due_date < now();
CREATE OR REPLACE VIEW agent_reminders AS
  SELECT id, loan_id, recorded_by, recorded_at FROM reminders;
GRANT SELECT ON agent_overdue_loans, agent_reminders TO lib_agent_read;

GRANT SELECT ON loans, reminders TO lib_agent_act;
GRANT INSERT (loan_id, recorded_by) ON reminders TO lib_agent_act;
GRANT USAGE ON SEQUENCE reminders_id_seq TO lib_agent_act;

-- A grant cannot limit a value, so a trigger does. It applies to the login lib_agent_act and to nobody else.
-- The function pins its search_path (pg_temp last) and names its tables with the schema: otherwise a
-- temporary table named loans, which any login may create, would be read in place of the real one
-- (db/agent.sql is checked for exactly that by scripts/06-agents.sh).
--   reminders: the login may only write a reminder whose loan is open and past due
-- What the login can still do is what a reminder is. It is not limited in HOW MANY loans it reminds, only
-- in what each reminder may be - and the unique index allows one per loan, ever.
CREATE OR REPLACE FUNCTION limit_agent_reminders() RETURNS trigger LANGUAGE plpgsql
  SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
  ln public.loans%ROWTYPE;
BEGIN
  IF session_user = 'lib_agent_act' THEN
    SELECT * INTO ln FROM public.loans WHERE id = NEW.loan_id;
    IF NOT FOUND OR ln.status <> 'out' OR ln.due_date >= now() THEN
      RAISE EXCEPTION 'a reminder is only for an overdue open loan';
    END IF;
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS reminders_limit_agent ON public.reminders;
CREATE TRIGGER reminders_limit_agent BEFORE INSERT ON public.reminders
  FOR EACH ROW EXECUTE FUNCTION limit_agent_reminders();
