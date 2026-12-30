CREATE OR REPLACE VIEW marts.stock_expected AS
WITH tray AS (
    SELECT value::numeric AS size
    FROM staging.settings
    WHERE setting = 'Eggs_per_Tray'
),
as_of AS (
    SELECT MAX(entry_date) AS as_of_date
    FROM staging.daily_production
    WHERE entry_date <= (now() AT TIME ZONE 'Africa/Nairobi')::date
),
last_count AS (
    SELECT c.entry_date AS count_date, c.counted_trays
    FROM staging.stock_counts c
    CROSS JOIN as_of a
    WHERE c.counted_trays IS NOT NULL
      AND c.entry_date <= a.as_of_date
    ORDER BY c.entry_date DESC, c.sheet_row_id DESC
    LIMIT 1
),
prev_count AS (
    SELECT c.entry_date AS count_date, c.counted_trays
    FROM staging.stock_counts c
    CROSS JOIN last_count l
    WHERE c.counted_trays IS NOT NULL
      AND c.entry_date < l.count_date
    ORDER BY c.entry_date DESC, c.sheet_row_id DESC
    LIMIT 1
)
SELECT
    a.as_of_date,
    m.trays_produced,
    m.trays_sold,
    l.counted_trays + m.trays_produced - m.trays_sold AS expected_trays,
    l.count_date                                      AS last_count_date,
    l.counted_trays                                   AS last_count_trays,
    l.counted_trays - (p.counted_trays + b.trays_produced - b.trays_sold) AS variance_trays
FROM as_of a
CROSS JOIN tray t
LEFT JOIN last_count l ON true
LEFT JOIN prev_count p ON true
LEFT JOIN LATERAL (
    SELECT
        CASE WHEN l.count_date IS NULL THEN NULL
             ELSE COALESCE((SELECT SUM(d.eggs - COALESCE(d.broken, 0))
                            FROM staging.daily_production d
                            WHERE d.entry_date > l.count_date AND d.entry_date <= a.as_of_date), 0) / t.size
        END AS trays_produced,
        CASE WHEN l.count_date IS NULL THEN NULL
             ELSE COALESCE((SELECT SUM(s.trays)
                            FROM staging.sales s
                            WHERE s.entry_date > l.count_date AND s.entry_date <= a.as_of_date), 0)
        END AS trays_sold
) m ON true
LEFT JOIN LATERAL (
    SELECT
        CASE WHEN p.count_date IS NULL THEN NULL
             ELSE COALESCE((SELECT SUM(d.eggs - COALESCE(d.broken, 0))
                            FROM staging.daily_production d
                            WHERE d.entry_date > p.count_date AND d.entry_date <= l.count_date), 0) / t.size
        END AS trays_produced,
        CASE WHEN p.count_date IS NULL THEN NULL
             ELSE COALESCE((SELECT SUM(s.trays)
                            FROM staging.sales s
                            WHERE s.entry_date > p.count_date AND s.entry_date <= l.count_date), 0)
        END AS trays_sold
) b ON true;