CREATE OR REPLACE VIEW marts.alert_stale_table AS
WITH a AS (
    SELECT as_of_date, today_nairobi FROM marts.as_of
),
last_entry AS (
    SELECT 'daily_production'::text AS table_name,
           (SELECT MAX(entry_date) FROM staging.daily_production, a WHERE entry_date <= a.today_nairobi) AS last_date,
           marts.setting_num('Alert_Stale_Daily_Production_Days', 1)::integer AS limit_days
    UNION ALL
    SELECT 'sales',
           (SELECT MAX(entry_date) FROM staging.sales, a WHERE entry_date <= a.today_nairobi),
           marts.setting_num('Alert_Stale_Sales_Days', 3)::integer
    UNION ALL
    SELECT 'ledger',
           (SELECT MAX(entry_date) FROM staging.ledger, a WHERE entry_date <= a.today_nairobi),
           marts.setting_num('Alert_Stale_Ledger_Days', 7)::integer
    UNION ALL
    SELECT 'events',
           (SELECT MAX(entry_date) FROM staging.events, a WHERE entry_date <= a.today_nairobi),
           marts.setting_num('Alert_Stale_Events_Days', 365)::integer
)
SELECT
    a.as_of_date,
    ('stale_table|' || l.table_name)::text                                       AS alert_key,
    'stale_table'::text                                                          AS alert_type,
    (CASE WHEN a.today_nairobi - l.last_date > 3 * l.limit_days THEN 'critical' ELSE 'warning' END)::text AS severity,
    l.table_name::text                                                           AS table_name,
    NULL::text                                                                   AS batch,
    NULL::integer                                                                AS sheet_row_id,
    (a.today_nairobi - l.last_date)::numeric                                     AS metric_value,
    l.limit_days::numeric                                                        AS threshold_value,
    'days'::text                                                                 AS unit,
    l.last_date                                                                  AS since_date,
    (a.today_nairobi - l.last_date)::integer                                     AS days_active,
    format('The %s table has had no new entry for %s days (the last was %s). Limit: %s days.',
           l.table_name, a.today_nairobi - l.last_date, to_char(l.last_date, 'DD Mon YYYY'), l.limit_days) AS message
FROM last_entry l
CROSS JOIN a
WHERE l.last_date IS NOT NULL
  AND a.today_nairobi - l.last_date > l.limit_days;
