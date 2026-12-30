CREATE OR REPLACE VIEW marts.daily_metrics AS
SELECT
    entry_date,
    batch,
    birds_start,
    eggs,
    broken,
    dead,
    feed_kg,
    lay_rate,
    ROUND(
        SUM(eggs) OVER w * 100.0
        / NULLIF(SUM(birds_start) OVER w, 0),
        2
    ) AS lay_rate_7d,
    ROUND(dead::numeric / NULLIF(birds_start, 0) * 100, 2) AS death_rate_pct,
    ROUND(broken::numeric / NULLIF(eggs, 0) * 100, 2)      AS broken_pct
FROM staging.daily_production
WINDOW w AS (
    PARTITION BY batch
    ORDER BY entry_date
    RANGE BETWEEN INTERVAL '6 days' PRECEDING AND CURRENT ROW
)
ORDER BY batch, entry_date;

