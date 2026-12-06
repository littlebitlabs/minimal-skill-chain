-- One door per audience (chain step "govern"). A row rule binds ONE column of ONE object to a header, and
-- it cannot follow a relation or a literal - so each audience gets a view that carries its scope column.
-- Created after the schema; Minimal indexes a view like a table. Granted to box_api: a view that is not
-- granted (and not indexed) is not served at all.

-- what is on sale: seats still open, with the event's name and price; a literal WHERE, the same for every fan
CREATE VIEW open_seats AS
  SELECT s.id, s.event_id, e.name AS event_name, e.venue, e.starts_at, s.seat_no, e.price_cents
  FROM seats s JOIN events e ON e.id = s.event_id
  WHERE s.state = 'open';

-- a fan's own tickets: the order carries fan_id, the rule binds it
CREATE VIEW my_orders AS
  SELECT o.id, o.fan_id, o.event_id, e.name AS event_name, s.seat_no, o.status, o.amount_cents, o.created_at
  FROM orders o JOIN events e ON e.id = o.event_id JOIN seats s ON s.id = o.seat_id;

-- the gate's door: one row per ticket per staff member of its event, found through the assignment table;
-- viewer_id is the staff id, the rule binds it. No amounts at the gate.
CREATE VIEW gate_tickets AS
  SELECT o.id, se.staff_id AS viewer_id, o.event_id, e.name AS event_name, s.seat_no, o.status, o.fan_id
  FROM orders o
  JOIN staff_events se ON se.event_id = o.event_id
  JOIN events e ON e.id = o.event_id
  JOIN seats s ON s.id = o.seat_id;

-- an organiser's sales: the view carries the event's organiser, the rule binds it
CREATE VIEW organiser_sales AS
  SELECT o.id, e.organiser_id, o.event_id, e.name AS event_name, s.seat_no, o.status, o.amount_cents, o.created_at
  FROM orders o JOIN events e ON e.id = o.event_id JOIN seats s ON s.id = o.seat_id;

GRANT SELECT ON open_seats, my_orders, gate_tickets, organiser_sales TO box_api;
