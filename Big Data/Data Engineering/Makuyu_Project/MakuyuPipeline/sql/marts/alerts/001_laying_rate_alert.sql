WITH cfg AS (
    SELECT 5::numeric AS points_below,
           2          AS consecutive_days,
           5          AS critical_after_days,
           5          AS min_prior_days
),
as_of AS (
    SELECT MAX(entry_date) AS as_of_date
    FROM staging.daily_production
    WHERE entry_date IS NOT NULL
),
farm_day AS (
    SELECT entry_date,
           SUM(eggs)::numeric / NULLIF(SUM(birds_start), 0) * 100 AS lay_rate
    FROM staging.daily_production
    WHERE entry_date IS NOT NULL
    GROUP BY entry_date
),
with_avg AS (
    SELECT entry_date,
           lay_rate,
           AVG(lay_rate)   OVER w AS prior_avg,
           COUNT(lay_rate) OVER w AS prior_days
    FROM farm_day
    WINDOW w AS (ORDER BY entry_date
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
                THEN entry_date - (ROW_NUMBER() OVER (PARTITION BY is_drop ORDER BY entry_date))::int
           END AS grp
    FROM flagged f
),
streaks AS (
    SELECT r.*,
           CASE WHEN is_drop THEN ROW_NUMBER() OVER (PARTITION BY grp ORDER BY entry_date) END AS days_in_row,
           CASE WHEN is_drop THEN MIN(entry_date) OVER (PARTITION BY grp) END                  AS streak_start
    FROM runs r
)
SELECT
    a.as_of_date,
    'laying_drop|farm'::text                                                    AS alert_key,
    'laying_drop'::text                                                         AS alert_type,
    CASE WHEN s.days_in_row >= c.critical_after_days THEN 'critical' ELSE 'warning' END AS severity,
    'daily_production'::text                                                    AS table_name,
    NULL::text                                                                  AS batch,
    NULL::integer                                                               AS sheet_row_id,
    ROUND(s.prior_avg - s.lay_rate, 1)                                          AS metric_value,
    c.points_below                                                              AS threshold_value,
    'points'::text                                                              AS unit,
    s.streak_start                                                              AS since_date,
    s.days_in_row::integer                                                      AS days_active,
    format('Laying is %s%%, %s points below the 7-day average (%s%%). Day %s in a row.',
           ROUND(s.lay_rate, 1), ROUND(s.prior_avg - s.lay_rate, 1), ROUND(s.prior_avg, 1), s.days_in_row) AS message
FROM as_of a
JOIN streaks s ON s.entry_date = a.as_of_date
CROSS JOIN cfg c
WHERE s.is_drop
  AND s.days_in_row >= c.consecutive_days;