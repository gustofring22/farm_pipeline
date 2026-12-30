CREATE OR REPLACE VIEW marts.alert_missing_entry AS
WITH cfg AS (
    SELECT marts.setting_num('Alert_Missing_Lookback_Days', 30)::integer  AS lookback_days,
           marts.setting_num('Alert_Missing_Critical_Days', 3)::integer   AS critical_days
),
a AS (
    SELECT as_of_date FROM marts.as_of
),
last_seen AS (
    SELECT p.batch, MAX(p.entry_date) AS last_date
    FROM staging.daily_production p
    CROSS JOIN a
    WHERE p.batch IS NOT NULL
      AND p.entry_date IS NOT NULL
      AND p.entry_date <= a.as_of_date
    GROUP BY p.batch
)
SELECT
    a.as_of_date,
    ('missing_entry|' || l.batch)::text                                          AS alert_key,
    'missing_entry'::text                                                        AS alert_type,
    (CASE WHEN (a.as_of_date - l.last_date) >= c.critical_days THEN 'critical' ELSE 'warning' END)::text AS severity,
    'daily_production'::text                                                     AS table_name,
    l.batch::text                                                                AS batch,
    NULL::integer                                                                AS sheet_row_id,
    (a.as_of_date - l.last_date)::numeric                                        AS metric_value,
    0::numeric                                                                   AS threshold_value,
    'days'::text                                                                 AS unit,
    (l.last_date + 1)                                                            AS since_date,
    (a.as_of_date - l.last_date)::integer                                        AS days_active,
    format('Batch %s: no production entry since %s (%s day%s missing).',
           l.batch, to_char(l.last_date, 'DD Mon'), a.as_of_date - l.last_date,
           CASE WHEN a.as_of_date - l.last_date > 1 THEN 's' ELSE '' END)        AS message
FROM last_seen l
CROSS JOIN a
CROSS JOIN cfg c
WHERE l.last_date <  a.as_of_date
  AND l.last_date >= a.as_of_date - c.lookback_days

UNION ALL

SELECT
    a.as_of_date,
    ('missing_entry|' || p.batch)::text,
    'missing_entry'::text,
    'warning'::text,
    'daily_production'::text,
    p.batch::text,
    p.sheet_row_id::integer,
    ((p.eggs IS NULL)::int + (p.birds_start IS NULL)::int)::numeric,
    0::numeric,
    'fields'::text,
    a.as_of_date,
    1::integer,
    format('Batch %s: the entry for %s has no %s.',
           p.batch, to_char(a.as_of_date, 'DD Mon'),
           CASE WHEN p.eggs IS NULL AND p.birds_start IS NULL THEN 'egg count or bird count'
                WHEN p.eggs IS NULL THEN 'egg count'
                ELSE 'bird count' END)
FROM staging.daily_production p
JOIN a ON p.entry_date = a.as_of_date
WHERE p.batch IS NOT NULL
  AND (p.eggs IS NULL OR p.birds_start IS NULL);
