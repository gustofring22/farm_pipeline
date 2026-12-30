CREATE OR REPLACE VIEW marts.alert_feed_low AS
WITH cfg AS (
    SELECT marts.setting_num('Alert_Feed_Days', 10)                AS limit_days,
           marts.setting_num('Alert_Feed_Critical_Days', 3)        AS critical_days,
           marts.setting_num('Bag_kg', 70)                         AS bag_kg,
           marts.setting_num('Feed_Opening_Kg', NULL::numeric)     AS opening_kg,
           marts.setting_date('Feed_Opening_Date')                 AS opening_date,
           5                                                       AS min_logged_days
),
a AS (
    SELECT as_of_date FROM marts.as_of
),
daily_use AS (
    SELECT entry_date, SUM(feed_kg) AS kg
    FROM staging.daily_production
    WHERE feed_kg IS NOT NULL
      AND entry_date IS NOT NULL
    GROUP BY entry_date
),
recent AS (
    SELECT AVG(d.kg) AS avg_kg, COUNT(*) AS days_logged
    FROM daily_use d
    CROSS JOIN a
    WHERE d.entry_date >  a.as_of_date - 7
      AND d.entry_date <= a.as_of_date
),
stock AS (
    SELECT c.opening_kg
           + COALESCE((SELECT SUM(l.bags) * c.bag_kg
                       FROM staging.ledger l
                       WHERE lower(trim(l.direction)) = 'money out'
                         AND lower(trim(l.category))  = 'feed'
                         AND l.bags IS NOT NULL
                         AND l.entry_date >  c.opening_date
                         AND l.entry_date <= a.as_of_date), 0)
           - COALESCE((SELECT SUM(d.kg)
                       FROM daily_use d
                       WHERE d.entry_date >  c.opening_date
                         AND d.entry_date <= a.as_of_date), 0) AS on_hand_kg
    FROM cfg c
    CROSS JOIN a
)
SELECT
    a.as_of_date,
    'feed_low|farm'::text                                                        AS alert_key,
    'feed_low'::text                                                             AS alert_type,
    (CASE WHEN s.on_hand_kg / r.avg_kg < c.critical_days THEN 'critical' ELSE 'warning' END)::text AS severity,
    'daily_production'::text                                                     AS table_name,
    NULL::text                                                                   AS batch,
    NULL::integer                                                                AS sheet_row_id,
    ROUND(s.on_hand_kg / r.avg_kg, 1)                                            AS metric_value,
    c.limit_days::numeric                                                        AS threshold_value,
    'days'::text                                                                 AS unit,
    a.as_of_date                                                                 AS since_date,
    1::integer                                                                   AS days_active,
    format('About %s days of feed left (%s kg on hand, using %s kg a day). Order feed soon.',
           ROUND(s.on_hand_kg / r.avg_kg, 1), ROUND(s.on_hand_kg), ROUND(r.avg_kg)) AS message
FROM a
CROSS JOIN cfg c
CROSS JOIN recent r
CROSS JOIN stock s
WHERE c.opening_kg IS NOT NULL
  AND c.opening_date IS NOT NULL
  AND r.days_logged >= c.min_logged_days
  AND r.avg_kg > 0
  AND s.on_hand_kg / r.avg_kg < c.limit_days;
