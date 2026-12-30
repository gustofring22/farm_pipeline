-- 003_load_staging.sql: raw -> staging

CREATE OR REPLACE FUNCTION staging.to_num(t text) RETURNS numeric
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    RETURN NULLIF(replace(trim(t), ',', ''), '')::numeric;
EXCEPTION WHEN others THEN
    RETURN NULL;
END $$;

CREATE OR REPLACE FUNCTION staging.to_int(t text) RETURNS integer
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
    RETURN round(staging.to_num(t))::integer;
EXCEPTION WHEN others THEN
    RETURN NULL;
END $$;

CREATE OR REPLACE FUNCTION staging.to_date(t text) RETURNS date
LANGUAGE plpgsql STABLE AS $$
BEGIN
    RETURN NULLIF(trim(t), '')::date;
EXCEPTION WHEN others THEN
    RETURN NULL;
END $$;

-- Rows that cannot be loaded because a required field is missing or unparseable
INSERT INTO staging.dq_issues (run_id, source_table, source_row, rule, severity, detail)
SELECT run_id, 'daily_production', sheet_row_id, 'missing_required_field', 'error',
       'entry_date or batch is empty or not a valid value'
FROM raw.daily_production
WHERE staging.to_date(entry_date) IS NULL OR NULLIF(trim(batch), '') IS NULL
ON CONFLICT ON CONSTRAINT uq_dq_issue DO NOTHING;

INSERT INTO staging.dq_issues (run_id, source_table, source_row, rule, severity, detail)
SELECT run_id, 'stock_counts', sheet_row_id, 'missing_required_field', 'error',
       'entry_date is empty or not a valid date'
FROM raw.stock_counts
WHERE staging.to_date(entry_date) IS NULL
ON CONFLICT ON CONSTRAINT uq_dq_issue DO NOTHING;

-- daily_production: one row per (entry_date, batch), latest raw row wins
WITH parsed AS (
    SELECT
        staging.to_date(entry_date)        AS entry_date,
        NULLIF(trim(batch), '')            AS batch,
        staging.to_int(birds_start)        AS birds_start,
        staging.to_int(eggs)               AS eggs,
        staging.to_int(broken)             AS broken,
        staging.to_int(dead)               AS dead,
        staging.to_num(feed_kg)            AS feed_kg,
        NULLIF(trim(notes), '')            AS notes,
        staging.to_num(replace(lay_rate_auto, '%', ''))
            / CASE WHEN position('%' in lay_rate_auto) > 0 THEN 100 ELSE 1 END AS lay_rate,
        run_id, sheet_row_id, ingested_at
    FROM raw.daily_production
)
INSERT INTO staging.daily_production
    (entry_date, batch, birds_start, eggs, broken, dead, feed_kg, notes, lay_rate, run_id, sheet_row_id)
SELECT DISTINCT ON (entry_date, batch)
    entry_date, batch, birds_start, eggs, broken, dead, feed_kg, notes, lay_rate, run_id, sheet_row_id
FROM parsed
WHERE entry_date IS NOT NULL AND batch IS NOT NULL
ORDER BY entry_date, batch, ingested_at DESC, sheet_row_id DESC
ON CONFLICT ON CONSTRAINT uq_stg_production_date_batch DO UPDATE SET
    birds_start  = EXCLUDED.birds_start,
    eggs         = EXCLUDED.eggs,
    broken       = EXCLUDED.broken,
    dead         = EXCLUDED.dead,
    feed_kg      = EXCLUDED.feed_kg,
    notes        = EXCLUDED.notes,
    lay_rate     = EXCLUDED.lay_rate,
    run_id       = EXCLUDED.run_id,
    sheet_row_id = EXCLUDED.sheet_row_id,
    loaded_at    = now();

-- sales
INSERT INTO staging.sales
    (entry_date, customer, trays, price_per_tray, total_amount, paid, channel, notes, run_id, sheet_row_id)
SELECT DISTINCT ON (sheet_row_id)
    staging.to_date(entry_date), NULLIF(trim(customer), ''), staging.to_int(trays),
    staging.to_num(price_per_tray), staging.to_num(amount_auto),
    NULLIF(trim(paid), ''), NULLIF(trim(channel), ''), NULLIF(trim(notes), ''),
    run_id, sheet_row_id
FROM raw.sales
ORDER BY sheet_row_id, ingested_at DESC
ON CONFLICT ON CONSTRAINT uq_stg_sales_row DO UPDATE SET
    entry_date     = EXCLUDED.entry_date,
    customer       = EXCLUDED.customer,
    trays          = EXCLUDED.trays,
    price_per_tray = EXCLUDED.price_per_tray,
    total_amount   = EXCLUDED.total_amount,
    paid           = EXCLUDED.paid,
    channel        = EXCLUDED.channel,
    notes          = EXCLUDED.notes,
    run_id         = EXCLUDED.run_id,
    loaded_at      = now();

-- ledger
INSERT INTO staging.ledger
    (entry_date, direction, category, description, bags, amount_kes, paid_by, notes, run_id, sheet_row_id)
SELECT DISTINCT ON (sheet_row_id)
    staging.to_date(entry_date), NULLIF(trim(direction), ''), NULLIF(trim(category), ''),
    NULLIF(trim(description), ''), staging.to_num(bags), staging.to_num(amount_kes),
    NULLIF(trim(paid_by), ''), NULLIF(trim(notes), ''), run_id, sheet_row_id
FROM raw.ledger
ORDER BY sheet_row_id, ingested_at DESC
ON CONFLICT ON CONSTRAINT uq_stg_ledger_row DO UPDATE SET
    entry_date  = EXCLUDED.entry_date,
    direction   = EXCLUDED.direction,
    category    = EXCLUDED.category,
    description = EXCLUDED.description,
    bags        = EXCLUDED.bags,
    amount_kes  = EXCLUDED.amount_kes,
    paid_by     = EXCLUDED.paid_by,
    notes       = EXCLUDED.notes,
    run_id      = EXCLUDED.run_id,
    loaded_at   = now();

-- stock_counts
INSERT INTO staging.stock_counts
    (entry_date, counted_trays, counted_by, notes, run_id, sheet_row_id)
SELECT DISTINCT ON (sheet_row_id)
    staging.to_date(entry_date), staging.to_int(counted_trays),
    NULLIF(trim(counted_by), ''), NULLIF(trim(notes), ''), run_id, sheet_row_id
FROM raw.stock_counts
WHERE staging.to_date(entry_date) IS NOT NULL
ORDER BY sheet_row_id, ingested_at DESC
ON CONFLICT ON CONSTRAINT uq_stg_stock_counts_row DO UPDATE SET
    entry_date    = EXCLUDED.entry_date,
    counted_trays = EXCLUDED.counted_trays,
    counted_by    = EXCLUDED.counted_by,
    notes         = EXCLUDED.notes,
    run_id        = EXCLUDED.run_id,
    loaded_at     = now();

-- events
INSERT INTO staging.events
    (entry_date, event_type, batch, details, run_id, sheet_row_id)
SELECT DISTINCT ON (sheet_row_id)
    staging.to_date(entry_date), NULLIF(trim(event_type), ''), NULLIF(trim(batch), ''),
    NULLIF(trim(details), ''), run_id, sheet_row_id
FROM raw.events
ORDER BY sheet_row_id, ingested_at DESC
ON CONFLICT ON CONSTRAINT uq_stg_events_row DO UPDATE SET
    entry_date = EXCLUDED.entry_date,
    event_type = EXCLUDED.event_type,
    batch      = EXCLUDED.batch,
    details    = EXCLUDED.details,
    run_id     = EXCLUDED.run_id,
    loaded_at  = now();

-- settings: lowercase keys, sheet values overwrite the defaults
INSERT INTO staging.settings (setting, value, note)
SELECT DISTINCT ON (lower(trim(setting)))
    lower(trim(setting)), trim(value), NULLIF(trim(note), '')
FROM raw.settings
WHERE NULLIF(trim(setting), '') IS NOT NULL AND NULLIF(trim(value), '') IS NOT NULL
ORDER BY lower(trim(setting)), ingested_at DESC, sheet_row_id DESC
ON CONFLICT (setting) DO UPDATE SET
    value      = EXCLUDED.value,
    note       = COALESCE(EXCLUDED.note, staging.settings.note),
    updated_at = now();