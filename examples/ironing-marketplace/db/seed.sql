-- Synthetic rows, chosen so that every audience sees something different.
INSERT INTO settings (default_price_per_piece, min_price_per_piece, max_price_per_piece, pickup_fee, currency,
  min_pieces, max_pieces, max_open_orders_per_customer, max_active_jobs_per_provider, max_radius_km,
  default_radius_km, turnaround_hours, request_expiry_hours, reminder_grace_minutes, timezone, support_phone,
  refresh_seconds)
VALUES (10, 5, 30, 0, '', 1, 200, 3, 5, 20, 3, 24, 12, 0, 'UTC', '+00 00000 00000', 5);

INSERT INTO customers (id, name, phone, address, lat, lng) VALUES
  ('cara', 'Cara', '+00 90000 00001', '4 Lake Road',    12.970, 77.590),
  ('carl', 'Carl', '+00 90000 00002', '18 Garden Lane', 12.976, 77.590),
  ('cleo', 'Cleo', '+00 90000 00003', '2 East Street',  12.970, 77.660),
  ('cody', 'Cody', '+00 90000 00004', '51 South Park',  12.930, 77.590);

-- pia: an ironman, 2 km, no price of her own. paul: a shop, 5 km, 12. priya: a shop to the east, 3 km, 8.
INSERT INTO providers (id, name, phone, kind, lat, lng, radius_km, price_per_piece) VALUES
  ('pia',   'Pia Press',      '+00 80000 00001', 'ironman', 12.980, 77.590, 2, NULL),
  ('paul',  'Paul & Sons',    '+00 80000 00002', 'shop',    12.950, 77.590, 5, 12),
  ('priya', 'Priya Pressing', '+00 80000 00003', 'shop',    12.970, 77.670, 3, 8);

-- Orders 1-3 are open requests.
INSERT INTO orders (customer_id, piece_count, price_cap, pickup_fee, address, lat, lng, requested_at)
SELECT c.id, v.pieces, v.cap, 0, c.address, c.lat, c.lng, now() - v.age
FROM (VALUES (1, 'cara', 5, 15, interval '20 minutes'),
             (2, 'cleo', 8, 10, interval '15 minutes'),
             (3, 'cody', 12, 12, interval '10 minutes')) AS v (n, customer, pieces, cap, age)
JOIN customers c ON c.id = v.customer
ORDER BY v.n;

-- Orders 4-7 are further along. 4 and 7 are overdue.
INSERT INTO orders (customer_id, provider_id, status, piece_count, price_cap, price_per_piece, pickup_fee,
  address, lat, lng, picked_up_count, delivered_count, received_count, requested_at, accepted_at, due_at)
SELECT c.id, v.provider, v.status, v.pieces, 15, v.price, 0, c.address, c.lat, c.lng,
       v.picked, v.delivered, v.delivered, now() - v.age, now() - v.age, now() - v.age + interval '24 hours'
FROM (VALUES (4, 'carl', 'paul', 'accepted',  6, 12, NULL::int, NULL::int, interval '30 hours'),
             (5, 'cara', 'pia',  'completed', 4, 10, 4,         4,         interval '48 hours'),
             (6, 'carl', 'pia',  'picked_up', 7, 10, 7,         NULL,      interval '3 hours'),
             (7, 'cody', 'paul', 'pressed',   9, 12, 9,         NULL,      interval '26 hours'))
     AS v (n, customer, provider, status, pieces, price, picked, delivered, age)
JOIN customers c ON c.id = v.customer
ORDER BY v.n;

INSERT INTO payments (order_id, amount, method, recorded_by) VALUES (5, 40, 'cash', 'pia');
