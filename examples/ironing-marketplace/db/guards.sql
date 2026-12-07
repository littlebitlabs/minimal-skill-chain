-- What the database keeps true whoever writes, beyond the CHECKs in schema.sql.
CREATE UNIQUE INDEX uq_payment_per_order ON payments (order_id);
CREATE UNIQUE INDEX uq_reminder_per_order ON reminders (order_id);

-- Once a provider has won an order, nobody else can take it over.
CREATE FUNCTION keep_the_winner() RETURNS trigger LANGUAGE plpgsql
  SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
  IF OLD.provider_id IS NOT NULL AND NEW.provider_id IS DISTINCT FROM OLD.provider_id THEN
    RAISE EXCEPTION 'an order keeps the provider who won it';
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_order_provider_fixed BEFORE UPDATE ON orders
  FOR EACH ROW EXECUTE FUNCTION keep_the_winner();
