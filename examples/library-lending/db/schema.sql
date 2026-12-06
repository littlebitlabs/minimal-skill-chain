-- The library-lending backend (chain step "model"): seven plain tables.
-- Ids that point at a person are text (mia, lena, ...) so a row rule can bind them to X-User-Id.
-- The shape itself carries the two invariants the problem statement names:
--   * no copy is lent twice at once  -> uq_open_loan_per_copy (one OPEN loan per copy)
--   * one reminder per loan, ever    -> uq_reminder_per_loan (and the ON CONFLICT claim rides on it)

CREATE TABLE members (
  id text PRIMARY KEY,
  name text NOT NULL,
  email text NOT NULL                              -- contact detail: the table stays hidden
);
CREATE TABLE branches (
  id text PRIMARY KEY,
  name text NOT NULL
);
CREATE TABLE librarians (
  id text PRIMARY KEY,
  name text NOT NULL,
  branch_id text NOT NULL REFERENCES branches (id) -- the membership table the branch scope joins through
);
CREATE TABLE books (
  id serial PRIMARY KEY,
  title text NOT NULL,
  author text NOT NULL,
  isbn text NOT NULL UNIQUE
);
CREATE TABLE copies (
  id serial PRIMARY KEY,
  book_id integer NOT NULL REFERENCES books (id),
  branch_id text NOT NULL REFERENCES branches (id),
  status text NOT NULL DEFAULT 'available' CHECK (status IN ('available', 'out', 'repair'))
);
CREATE TABLE loans (
  id serial PRIMARY KEY,
  copy_id integer NOT NULL REFERENCES copies (id),
  member_id text NOT NULL REFERENCES members (id),
  borrowed_at timestamptz NOT NULL DEFAULT now(),
  due_date timestamptz NOT NULL,
  returned_at timestamptz,
  status text NOT NULL DEFAULT 'out' CHECK (status IN ('out', 'returned'))
);
CREATE UNIQUE INDEX uq_open_loan_per_copy ON loans (copy_id) WHERE status = 'out';
CREATE TABLE reminders (
  id serial PRIMARY KEY,
  loan_id integer NOT NULL REFERENCES loans (id),
  recorded_by text NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX uq_reminder_per_loan ON reminders (loan_id);
