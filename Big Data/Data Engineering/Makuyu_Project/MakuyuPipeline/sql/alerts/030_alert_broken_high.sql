CREATE OR REPLACE VIEW marts.alert_broken_high AS
WITH cfg AS (
    SELECT marts.setting_num('Alert_Broken_Pct', 1.2)::numeric AS limit_pct
),
todays_rows AS (
    SELECT p.sheet_row_id,
           p.batch,
           p.broken,
           p.broken::numeric * 100 / p.eggs AS pct
    FROM staging.daily_production p
    JOIN marts.as_of a ON p.entry_date = a.as_of_date
    WHERE p.batch IS NOT NULL
      AND p.broken IS NOT NULL
      AND p.eggs > 0
)
SELECT
    a.as_of_date,
    ('broken_high|' || t.batch)::text                                            AS alert_key,
    'broken_high'::text                                                          AS alert_type,
    (CASE WHEN t.pct > 2 * c.limit_pct THEN 'critical' ELSE 'warning' END)::text AS severity,
    'daily_production'::text                                                     AS table_name,
    t.batch::text                                                                AS batch,
    t.sheet_row_id::integer                                                      AS sheet_row_id,
    ROUND(t.pct, 2)                                                              AS metric_value,
    c.limit_pct                                                                  AS threshold_value,
    '%'::text                                                                    AS unit,
    a.as_of_date                                                                 AS since_date,
    1::integer                                                                   AS days_active,
    format('Batch %s: %s eggs broken on %s, %s%% of the day''s eggs (limit %s%%).',
           t.batch, t.broken, to_char(a.as_of_date, 'DD Mon'), ROUND(t.pct, 2), c.limit_pct) AS message
FROM todays_rows t
CROSS JOIN marts.as_of a
CROSS JOIN cfg c
WHERE t.pct > c.limit_pct;
