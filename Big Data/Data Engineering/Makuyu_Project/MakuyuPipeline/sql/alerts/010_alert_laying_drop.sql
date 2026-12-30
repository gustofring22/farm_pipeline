CREATE OR REPLACE VIEW marts.alert_laying_drop AS
WITH cfg AS (
    SELECT marts.setting_num('Alert_Laying_Drop_Points', 5)::numeric          AS points_below,
           marts.setting_num('Alert_Laying_Drop_Days', 2)::integer            AS consecutive_days,
           marts.setting_num('Alert_Laying_Critical_Days', 5)::integer        AS critical_after_days,
           marts.setting_num('Alert_Laying_Min_History_Days', 5)::integer     AS min_prior_days
),
batch_day AS (
    SELECT entry_date,
           batch,
           MAX(sheet_row_id)                                       AS sheet_row_id,
           SUM(eggs)::numeric / NULLIF(SUM(birds_start), 0) * 100  AS lay_rate
    FROM staging.daily_production
    WHERE entry_date IS NOT NULL
      AND batch IS NOT NULL
    GROUP BY entry_date, batch
),
with_avg AS (
    SELECT entry_date,
           batch,
           sheet_row_id,
           lay_rate,
           AVG(lay_rate)   OVER w AS prior_avg,
           COUNT(lay_rate) OVER w AS prior_days
    FROM batch_day
    WINDOW w AS (PARTITION BY batch
                 ORDER BY entry_date
                 RANGE BETWEEN interval '7 days' PRECEDING AND interval '1 day' PRECEDING)
),
flagged AS (
    SELECT w.*,
           COALESCE(w.prior_days >= c.min_prior_days
                    AND w.prior_avg - w.lay_rate > c.points_below, false) AS is_drop
    FROM with_avg w
    CROSS JOIN cfg c
),
runs AS (
    SELECT f.*,
           CASE WHEN is_drop
                THEN entry_date - (ROW_NUMBER() OVER (PARTITION BY batch, is_drop ORDER BY entry_date))::int
           END AS grp
    FROM flagged f
),
streaks AS (
    SELECT r.*,
           CASE WHEN is_drop THEN ROW_NUMBER() OVER (PARTITION BY batch, grp ORDER BY entry_date) END AS days_in_row,
           CASE WHEN is_drop THEN MIN(entry_date) OVER (PARTITION BY batch, grp) END                  AS streak_start
    FROM runs r
)
SELECT
    a.as_of_date,
    ('laying_drop|' || s.batch)::text                                            AS alert_key,
    'laying_drop'::text                                                          AS alert_type,
    (CASE WHEN s.days_in_row >= c.critical_after_days THEN 'critical' ELSE 'warning' END)::text AS severity,
    'daily_production'::text                                                     AS table_name,
    s.batch::text                                                                AS batch,
    s.sheet_row_id::integer                                                      AS sheet_row_id,
    ROUND(s.prior_avg - s.lay_rate, 1)                                           AS metric_value,
    c.points_below                                                               AS threshold_value,
    'points'::text                                                               AS unit,
    s.streak_start::date                                                         AS since_date,
    s.days_in_row::integer                                                       AS days_active,
    format('Batch %s laying is %s%%, %s points below its 7-day average (%s%%). Day %s in a row.',
           s.batch, ROUND(s.lay_rate, 1), ROUND(s.prior_avg - s.lay_rate, 1), ROUND(s.prior_avg, 1), s.days_in_row) AS message
FROM marts.as_of a
JOIN streaks s ON s.entry_date = a.as_of_date
CROSS JOIN cfg c
WHERE s.is_drop
  AND s.days_in_row >= c.consecutive_days;
