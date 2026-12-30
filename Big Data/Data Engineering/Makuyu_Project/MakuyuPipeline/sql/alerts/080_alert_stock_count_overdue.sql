CREATE OR REPLACE VIEW marts.alert_stock_count_overdue AS
WITH cfg AS (
    SELECT marts.setting_num('Alert_Stock_Count_Days', 14)::integer AS limit_days
),
last_count AS (
    SELECT MAX(c.entry_date) AS last_date
    FROM staging.stock_counts c
    CROSS JOIN marts.as_of a
    WHERE c.counted_trays IS NOT NULL
      AND c.entry_date <= a.as_of_date
)
SELECT
    a.as_of_date,
    'stock_count_overdue|farm'::text                                             AS alert_key,
    'stock_count_overdue'::text                                                  AS alert_type,
    'warning'::text                                                              AS severity,
    'stock_counts'::text                                                         AS table_name,
    NULL::text                                                                   AS batch,
    NULL::integer                                                                AS sheet_row_id,
    (a.as_of_date - l.last_date)::numeric                                        AS metric_value,
    c.limit_days::numeric                                                        AS threshold_value,
    'days'::text                                                                 AS unit,
    l.last_date                                                                  AS since_date,
    (a.as_of_date - l.last_date)::integer                                        AS days_active,
    (CASE WHEN l.last_date IS NULL
          THEN 'No physical stock count has been recorded.'
          ELSE format('No physical stock count for %s days. The last count was on %s.',
                      a.as_of_date - l.last_date, to_char(l.last_date, 'DD Mon YYYY')) END)::text AS message
FROM marts.as_of a
CROSS JOIN last_count l
CROSS JOIN cfg c
WHERE a.as_of_date IS NOT NULL
  AND (l.last_date IS NULL OR a.as_of_date - l.last_date > c.limit_days);
