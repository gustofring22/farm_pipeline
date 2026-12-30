-- 002_staging.sql: typed tables, data-quality flags and settings
CREATE TABLE IF NOT EXISTS staging.daily_production (
    prod_id       bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entry_date    date        NOT NULL,
    batch         text        NOT NULL,
    birds_start   integer,
    eggs          integer,
    broken        integer,              -- NULL = not entered, never 0
    dead    integer,              -- NULL = not entered, never 0
    feed_kg       numeric(10,2),
    notes         text,
    lay_rate      numeric(6,4),         -- sheet's own value, kept for reconciliation
    run_id        text        NOT NULL, -- last run that touched this row
    sheet_row_id  integer     NOT NULL,
    loaded_at     timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_stg_production_date_batch UNIQUE (entry_date, batch)
);

CREATE TABLE IF NOT EXISTS staging.sales (
    sale_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entry_date      date,
    customer        text,
    trays           integer,
    price_per_tray  numeric(10,2),
    total_amount    numeric(12,2),
    paid            text,
    channel         text,
    notes           text,
    run_id          text        NOT NULL,
    sheet_row_id    integer     NOT NULL,
    loaded_at       timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_stg_sales_row UNIQUE (sheet_row_id)
);

CREATE TABLE IF NOT EXISTS staging.ledger (
    ledger_id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entry_date    date,
    direction     text,
    category      text,
    description   text,
    bags          numeric(10,2),
    amount_kes    numeric(14,2),
    paid_by       text,
    notes         text,
    run_id        text        NOT NULL,
    sheet_row_id  integer     NOT NULL,
    loaded_at     timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_stg_ledger_row UNIQUE (sheet_row_id)
);

CREATE TABLE IF NOT EXISTS staging.stock_counts (
    count_id       bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entry_date     date        NOT NULL,
    counted_trays  integer,
    counted_by     text,
    notes          text,
    run_id         text        NOT NULL,
    sheet_row_id   integer     NOT NULL,
    loaded_at      timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_stg_stock_counts_row UNIQUE (sheet_row_id)
);

CREATE TABLE IF NOT EXISTS staging.events (
    event_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entry_date    date,
    event_type    text,
    batch         text,
    details       text,
    run_id        text        NOT NULL,
    sheet_row_id  integer     NOT NULL,
    loaded_at     timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_stg_events_row UNIQUE (sheet_row_id)
);

-- Data-quality flags: written by the checks, never auto-corrected
CREATE TABLE IF NOT EXISTS staging.dq_issues (
    issue_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_id        text        NOT NULL,
    source_table  text        NOT NULL,
    source_row    integer,
    rule          text        NOT NULL,
    severity      text        NOT NULL CHECK (severity IN ('error', 'warning')),
    detail        text,
    created_at    timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_dq_issue UNIQUE (run_id, source_table, source_row, rule)
);
CREATE INDEX IF NOT EXISTS ix_dq_issues_run ON staging.dq_issues (run_id);

-- Settings: keys are lowercase; the loader lowercases the sheet's keys
-- (Eggs_per_Tray -> eggs_per_tray) so sheet values overwrite these defaults
CREATE TABLE IF NOT EXISTS staging.settings (
    setting     text PRIMARY KEY,
    value       text NOT NULL,
    note        text,
    updated_at  timestamptz NOT NULL DEFAULT now()
);

INSERT INTO staging.settings (setting, value, note) VALUES
    ('eggs_per_tray',      '30',  'Tray size'),
    ('bag_kg',             '70',  'Assumed; Dec 2025 suggests about 61'),
    ('lay_drop_points',    '5',   'Points below 7-day average'),
    ('lay_drop_days',      '3',   'Consecutive days'),
    ('death_rate_max_pct', '0.3', 'Daily deaths as % of flock'),
    ('broken_max_pct',     '1.2', 'Broken as % of eggs'),
    ('unpaid_max_days',    '14',  'Days before an unpaid sale alerts'),
    ('feed_min_days',      '10',  'Feed cover warning')
ON CONFLICT (setting) DO NOTHING;