-- The audience doors (chain step "govern"). A row rule binds ONE column of ONE object to X-User-Id, and it
-- cannot follow a relation - so each scoped read is a view that carries its own scope column.
--   my_loans        the member's door: carries member_id (a real column of loans), rule binds it
--   branch_loans    the librarian's door: the branch scope crosses a relation (librarian -> branch -> copy),
--                   so the view joins the librarians membership table and carries librarian_id
--   available_copies  the open shelves: a literal WHERE, no rule, same rows for everyone allowed in

CREATE VIEW my_loans AS
  SELECT l.id, l.member_id, b.title, c.branch_id, l.borrowed_at, l.due_date, l.returned_at, l.status
  FROM loans l
  JOIN copies c ON c.id = l.copy_id
  JOIN books b  ON b.id = c.book_id;

CREATE VIEW branch_loans AS
  SELECT l.id, lb.id AS librarian_id, c.branch_id, b.title, l.member_id, l.due_date, l.status
  FROM loans l
  JOIN copies c     ON c.id = l.copy_id
  JOIN librarians lb ON lb.branch_id = c.branch_id
  JOIN books b      ON b.id = c.book_id;

CREATE VIEW available_copies AS
  SELECT c.id, b.title, b.author, c.branch_id
  FROM copies c
  JOIN books b ON b.id = c.book_id
  WHERE c.status = 'available';

GRANT SELECT ON my_loans, branch_loans, available_copies TO lib_api;
