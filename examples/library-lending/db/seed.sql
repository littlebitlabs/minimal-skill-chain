-- Synthetic rows that make every later check decidable: each audience's visible set differs.
--   members: mia (loans 1 and 3), max (loan 2), mo (none)
--   librarians: lena -> central (loans 1, 3), liam -> east (loan 2)
--   loans: 1 overdue (the agent's work), 2 out but not due, 3 returned
--   copies: 1, 2, 5 available (the open view); 3, 4 out

INSERT INTO members (id, name, email) VALUES
  ('mia', 'Mia',  'mia@example.test'),
  ('max', 'Max',  'max@example.test'),
  ('mo',  'Mo',   'mo@example.test');

INSERT INTO branches (id, name) VALUES
  ('central', 'Central Library'),
  ('east',    'East Branch');

INSERT INTO librarians (id, name, branch_id) VALUES
  ('lena', 'Lena', 'central'),
  ('liam', 'Liam', 'east');

INSERT INTO books (title, author, isbn) VALUES
  ('The Left Hand of Darkness', 'Ursula K. Le Guin', '978-0441478125'),  -- book 1
  ('Invisible Cities',          'Italo Calvino',     '978-0156453806'),  -- book 2
  ('The Dispossessed',          'Ursula K. Le Guin', '978-0061054884');  -- book 3

INSERT INTO copies (book_id, branch_id, status) VALUES
  (1, 'central', 'available'),   -- copy 1
  (1, 'east',    'available'),   -- copy 2
  (2, 'central', 'out'),         -- copy 3: loan 1 (mia, overdue)
  (3, 'east',    'out'),         -- copy 4: loan 2 (max, not due yet)
  (2, 'central', 'available');   -- copy 5: loan 3 (mia, returned)

INSERT INTO loans (copy_id, member_id, borrowed_at, due_date, returned_at, status) VALUES
  (3, 'mia', now() - interval '24 days', now() - interval '10 days', NULL, 'out'),       -- loan 1: overdue
  (4, 'max', now() - interval '4 days',  now() + interval '10 days', NULL, 'out'),       -- loan 2: not due
  (5, 'mia', now() - interval '40 days', now() - interval '26 days',
             now() - interval '30 days', 'returned');                                    -- loan 3: closed
