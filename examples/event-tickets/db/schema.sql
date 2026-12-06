-- The event-tickets backend (chain step "model"): ten plain tables.
-- Ids that point at a person are text (ana, gus, ollie, ...) so a row rule can bind them to X-User-Id.
-- The shape itself carries two guards: a seat exists once per event, and an order's event must be its
-- seat's event (the composite foreign key refuses a mismatched pair).

CREATE TABLE fans (
  id text PRIMARY KEY,
  name text NOT NULL
);
CREATE TABLE organisers (
  id text PRIMARY KEY,
  name text NOT NULL
);
CREATE TABLE gate_staff (
  id text PRIMARY KEY,
  name text NOT NULL
);
CREATE TABLE events (
  id serial PRIMARY KEY,
  organiser_id text NOT NULL REFERENCES organisers (id),
  name text NOT NULL,
  venue text NOT NULL,
  starts_at timestamptz NOT NULL,
  price_cents integer NOT NULL
);
CREATE TABLE seats (
  id serial PRIMARY KEY,
  event_id integer NOT NULL REFERENCES events (id),
  seat_no text NOT NULL,
  state text NOT NULL DEFAULT 'open',            -- open or sold
  UNIQUE (event_id, seat_no),                    -- a seat exists once
  UNIQUE (id, event_id)                          -- the target the orders foreign key points at
);
CREATE TABLE orders (
  id serial PRIMARY KEY,
  event_id integer NOT NULL REFERENCES events (id),
  seat_id integer NOT NULL,
  fan_id text NOT NULL REFERENCES fans (id),
  status text NOT NULL DEFAULT 'paid',           -- paid, scanned or refunded
  amount_cents integer NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  FOREIGN KEY (seat_id, event_id) REFERENCES seats (id, event_id)   -- an order's event is its seat's event
);
CREATE TABLE payments (
  id serial PRIMARY KEY,
  order_id integer NOT NULL REFERENCES orders (id),
  kind text NOT NULL,                            -- charge, refund or payout
  amount_cents integer NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE scans (
  id serial PRIMARY KEY,
  order_id integer NOT NULL REFERENCES orders (id),
  event_id integer NOT NULL REFERENCES events (id),
  staff_id text NOT NULL REFERENCES gate_staff (id),
  scanned_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE staff_events (
  staff_id text NOT NULL REFERENCES gate_staff (id),
  event_id integer NOT NULL REFERENCES events (id),
  PRIMARY KEY (staff_id, event_id)
);
CREATE TABLE internal_notes (
  id serial PRIMARY KEY,
  event_id integer NOT NULL REFERENCES events (id),
  note text NOT NULL
);
