-- One view per audience door. The column a row rule binds is named in each comment.

-- A customer's neighbourhood and its prices. Rule: customer_id.
CREATE VIEW providers_near_me AS
SELECT p.id, c.id AS customer_id, p.name, p.kind,
       round(distance_km(p.lat, p.lng, c.lat, c.lng)::numeric, 1) AS distance_km,
       price_for(p.price_per_piece, s) AS price_per_piece,
       p.accepting AND is_open(p.opens_at, p.closes_at, p.weekly_off, s.timezone) AS open_now
FROM customers c
CROSS JOIN settings s
JOIN providers p ON distance_km(p.lat, p.lng, c.lat, c.lng) <= least(p.radius_km, s.max_radius_km);

-- THE matching rule: which provider may take which request right now. The broadcast reads it and the accept
-- action re-checks it. No name, phone, address or coordinates. Rule: provider_id.
-- least/greatest ignore empty values, so a provider's own setting can only be stricter than the platform's.
CREATE VIEW open_requests AS
SELECT o.id, p.id AS provider_id,
       round(distance_km(p.lat, p.lng, o.lat, o.lng)::numeric, 1) AS distance_km,
       o.piece_count,
       price_for(p.price_per_piece, s) AS price_per_piece,
       o.pickup_fee,
       o.pickup_fee + o.piece_count * price_for(p.price_per_piece, s) AS estimate,
       o.requested_at
FROM orders o
CROSS JOIN settings s
JOIN providers p ON distance_km(p.lat, p.lng, o.lat, o.lng) <= least(p.radius_km, s.max_radius_km)
WHERE o.status = 'requested'
  AND o.requested_at > now() - make_interval(hours => s.request_expiry_hours)
  AND p.id <> o.customer_id
  AND p.accepting
  AND is_open(p.opens_at, p.closes_at, p.weekly_off, s.timezone)
  AND price_for(p.price_per_piece, s) <= o.price_cap
  AND o.piece_count >= greatest(p.min_pieces, s.min_pieces)
  AND (SELECT count(*) FROM orders j
       WHERE j.provider_id = p.id AND j.status IN ('accepted', 'picked_up', 'pressed'))
      < least(p.max_active_jobs, s.max_active_jobs_per_provider);

-- A customer's own orders, with the winner's name and phone. Rule: customer_id.
CREATE VIEW my_orders AS
SELECT o.id, o.customer_id, o.status, o.piece_count, o.price_cap, o.price_per_piece, o.pickup_fee,
       o.picked_up_count, o.delivered_count, o.received_count,
       o.pickup_fee + coalesce(o.picked_up_count, o.piece_count) * o.price_per_piece AS amount,
       o.requested_at, o.due_at,
       p.name AS provider_name, p.phone AS provider_phone,
       pay.amount AS paid_amount, pay.recorded_at AS paid_at,
       o.status = 'requested'
         AND o.requested_at <= now() - make_interval(hours => s.request_expiry_hours) AS expired
FROM orders o
CROSS JOIN settings s
LEFT JOIN providers p ON p.id = o.provider_id
LEFT JOIN payments pay ON pay.order_id = o.id;

-- The jobs a provider won, with what is needed to do them. Rule: provider_id.
CREATE VIEW provider_jobs AS
SELECT o.id, o.provider_id, o.status, c.name AS customer_name, c.phone AS customer_phone, o.address,
       o.lat, o.lng, o.piece_count, o.price_per_piece, o.pickup_fee, o.picked_up_count, o.delivered_count,
       o.pickup_fee + coalesce(o.picked_up_count, o.piece_count) * o.price_per_piece AS amount,
       o.accepted_at, o.due_at,
       pay.amount AS paid_amount, pay.recorded_at AS paid_at, r.recorded_at AS reminded_at
FROM orders o
JOIN customers c ON c.id = o.customer_id
LEFT JOIN payments pay ON pay.order_id = o.id
LEFT JOIN reminders r ON r.order_id = o.id
WHERE o.provider_id IS NOT NULL;

GRANT SELECT ON providers_near_me, open_requests, my_orders, provider_jobs TO iron_api;
GRANT SELECT ON open_requests TO iron_app;   -- accept re-checks the matching rule
