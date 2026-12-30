CREATE SCHEMA IF NOT EXISTS raw;

CREATE TABLE IF NOT EXISTS raw.daily_production (
    raw_id        bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_id        text        NOT NULL,
    ingested_at   timestamptz NOT NULL DEFAULT now(),
    sheet_row_id  integer     NOT NULL,
    entry_date    text,
    batch         text,
    birds_start   text,
    eggs          text,
    broken        text,
    dead          text,
    feed_kg       text,
    notes         text,
    lay_rate_auto text,
    CONSTRAINT uq_daily_production_run_row UNIQUE (run_id, sheet_row_id)
);

CREATE TABLE IF NOT EXISTS raw.sales (
    raw_id         bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_id         text        NOT NULL,
    ingested_at    timestamptz NOT NULL DEFAULT now(),
    sheet_row_id   integer     NOT NULL,
    entry_date     text,
    customer       text,
    trays          text,
    price_per_tray text,
    amount_auto    text,
    paid           text,
    channel        text,
    notes          text,
    CONSTRAINT uq_sales_run_row UNIQUE (run_id, sheet_row_id)
);

CREATE TABLE IF NOT EXISTS raw.ledger (
    raw_id        bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_id        text        NOT NULL,
    ingested_at   timestamptz NOT NULL DEFAULT now(),
    sheet_row_id  integer     NOT NULL,
    entry_date    text,
    direction     text,
    category      text,
    description   text,
    bags          text,
    amount_kes    text,
    paid_by       text,
    notes         text,
    CONSTRAINT uq_ledger_run_row UNIQUE (run_id, sheet_row_id)
);

CREATE TABLE IF NOT EXISTS raw.stock_counts (
    raw_id        bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_id        text        NOT NULL,
    ingested_at   timestamptz NOT NULL DEFAULT now(),
    sheet_row_id  integer     NOT NULL,
    entry_date    text,
    counted_trays text,
    counted_by    text,
    notes         text,
    CONSTRAINT uq_stock_counts_run_row UNIQUE (run_id, sheet_row_id)
);

CREATE TABLE IF NOT EXISTS raw.events (
    raw_id        bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_id        text        NOT NULL,
    ingested_at   timestamptz NOT NULL DEFAULT now(),
    sheet_row_id  integer     NOT NULL,
    entry_date    text,
    event_type    text,
    batch         text,
    details       text,
    CONSTRAINT uq_events_run_row UNIQUE (run_id, sheet_row_id)
);

CREATE TABLE IF NOT EXISTS raw.settings (
    raw_id        bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_id        text        NOT NULL,
    ingested_at   timestamptz NOT NULL DEFAULT now(),
    sheet_row_id  integer     NOT NULL,
    setting       text,
    value         text,
    note          text,
    CONSTRAINT uq_settings_run_row UNIQUE (run_id, sheet_row_id)
);

CREATE TABLE IF NOT EXISTS raw.lists (
    raw_id        bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    run_id        text        NOT NULL,
    ingested_at   timestamptz NOT NULL DEFAULT now(),
    sheet_row_id  integer     NOT NULL,
    customers     text,
    batches       text,
    channels      text,
    direction     text,
    categories    text,
    paid          text,
    event_types   text,
    CONSTRAINT uq_lists_run_row UNIQUE (run_id, sheet_row_id)
);