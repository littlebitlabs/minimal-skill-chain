-- Guards in the database, as well as in the definitions (chain step "logic"): the API is not the only way in.
-- The two unique indexes the problem statement names are part of the shape and live in db/schema.sql:
--   uq_open_loan_per_copy  ON loans (copy_id) WHERE status = 'out'   -- no copy is lent twice at once
--   uq_reminder_per_loan   ON reminders (loan_id)                    -- one reminder per loan, ever
-- The status CHECKs (copies, loans) are in db/schema.sql too. What is left:

ALTER TABLE loans     ADD CONSTRAINT loans_dates_sane        CHECK (due_date > borrowed_at);
ALTER TABLE loans     ADD CONSTRAINT loans_returned_is_dated CHECK (status != 'returned' OR returned_at IS NOT NULL);
ALTER TABLE reminders ADD CONSTRAINT reminders_recorder_set  CHECK (length(recorded_by) > 0);
