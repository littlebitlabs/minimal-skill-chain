-- Guards in the database, as well as in the definitions (chain step "logic"): the API is not the only way in.
-- They are not part of the schema's shape (db/schema.sql); they live in their own file, like the source repos'.

ALTER TABLE seats    ADD CONSTRAINT seats_state_known       CHECK (state IN ('open', 'sold'));
ALTER TABLE orders   ADD CONSTRAINT orders_status_known     CHECK (status IN ('paid', 'scanned', 'refunded'));
ALTER TABLE orders   ADD CONSTRAINT orders_amount_positive  CHECK (amount_cents > 0);
ALTER TABLE events   ADD CONSTRAINT events_price_range      CHECK (price_cents BETWEEN 1 AND 100000);
ALTER TABLE payments ADD CONSTRAINT payments_kind_known     CHECK (kind IN ('charge', 'refund', 'payout'));
ALTER TABLE payments ADD CONSTRAINT payments_amount_positive CHECK (amount_cents > 0);

-- A seat is sold once, whoever writes: the database refuses a second order for the same seat.
CREATE UNIQUE INDEX orders_one_per_seat ON orders (seat_id);
-- One scan per ticket.
CREATE UNIQUE INDEX scans_one_per_order ON scans (order_id);
-- One refund per ticket, whoever writes.
CREATE UNIQUE INDEX payments_one_refund_per_order ON payments (order_id) WHERE kind = 'refund';
