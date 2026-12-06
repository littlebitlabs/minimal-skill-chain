-- Synthetic sample rows, designed so every audience's visible ids differ (the govern checks are exact):
--   my_orders:        ana 1,3 · ben 2 · cy (none)
--   gate_tickets:     gus 1,2 (event 1) · gia 3 (event 2)
--   organiser_sales:  ollie 1,2 (events 1 and 3) · oren 3 (event 2)
--   open_seats:       3, 4, 6, 7, 8, 9

INSERT INTO fans (id, name) VALUES ('ana', 'Ana'), ('ben', 'Ben'), ('cy', 'Cy');
INSERT INTO organisers (id, name) VALUES ('ollie', 'Ollie'), ('oren', 'Oren');
INSERT INTO gate_staff (id, name) VALUES ('gus', 'Gus'), ('gia', 'Gia');

INSERT INTO events (organiser_id, name, venue, starts_at, price_cents) VALUES
  ('ollie', 'Riverside Concert', 'River Hall', '2026-12-05 19:00+00', 4500),
  ('oren',  'Comedy Night',      'Club 9',     '2026-12-06 20:00+00', 2500),
  ('ollie', 'Jazz Evening',      'River Hall', '2026-12-12 19:30+00', 1500);

INSERT INTO seats (event_id, seat_no, state) VALUES
  (1, 'A1', 'sold'), (1, 'A2', 'sold'), (1, 'A3', 'open'), (1, 'A4', 'open'),
  (2, 'B1', 'sold'), (2, 'B2', 'open'), (2, 'B3', 'open'),
  (3, 'C1', 'open'), (3, 'C2', 'open');

INSERT INTO orders (event_id, seat_id, fan_id, status, amount_cents) VALUES
  (1, 1, 'ana', 'paid', 4500),
  (1, 2, 'ben', 'paid', 4500),
  (2, 5, 'ana', 'paid', 2500);

INSERT INTO payments (order_id, kind, amount_cents) VALUES
  (1, 'charge', 4500), (2, 'charge', 4500), (3, 'charge', 2500),
  (1, 'payout', 4200);

INSERT INTO staff_events (staff_id, event_id) VALUES ('gus', 1), ('gia', 2);

INSERT INTO internal_notes (event_id, note) VALUES
  (1, 'Hold A4 for the venue owner'),
  (2, 'Comp list at the door');
