CREATE OR REPLACE VIEW marts.alert_unpaid_overdue AS
WITH cfg AS (
    SELECT marts.setting_num('Alert_Unpaid_Days', 14)::integer           AS limit_days,
           marts.setting_num('Alert_Unpaid_Critical_Days', 30)::integer  AS critical_days
),
unpaid AS (
    SELECT s.sheet_row_id,
           s.entry_date,
           s.trays,
           s.trays * s.price_per_tray      AS amount,
           lower(trim(s.paid))             AS paid_status,
           (a.as_of_date - s.entry_date)   AS days_unpaid
    FROM staging.sales s
    CROSS JOIN marts.as_of a
    WHERE lower(trim(s.paid)) IN ('no', 'part')
      AND s.entry_date IS NOT NULL
      AND s.entry_date <= a.as_of_date
)
SELECT
    a.as_of_date,
    ('unpaid_overdue|sales|' || u.sheet_row_id)::text                            AS alert_key,
    'unpaid_overdue'::text                                                       AS alert_type,
    (CASE WHEN u.days_unpaid > c.critical_days THEN 'critical' ELSE 'warning' END)::text AS severity,
    'sales'::text                                                                AS table_name,
    NULL::text                                                                   AS batch,
    u.sheet_row_id::integer                                                      AS sheet_row_id,
    u.days_unpaid::numeric                                                       AS metric_value,
    c.limit_days::numeric                                                        AS threshold_value,
    'days'::text                                                                 AS unit,
    u.entry_date                                                                 AS since_date,
    u.days_unpaid::integer                                                       AS days_active,
    format('Sales row %s: %s trays (%s) %s for %s days.',
           u.sheet_row_id,
           COALESCE(trim_scale(u.trays)::text, '?'),
           COALESCE(to_char(u.amount, 'FM999,999,990') || ' KES', 'amount not recorded'),
           CASE WHEN u.paid_status = 'part' THEN 'only part paid' ELSE 'unpaid' END,
           u.days_unpaid)                                                        AS message
FROM unpaid u
CROSS JOIN marts.as_of a
CROSS JOIN cfg c
WHERE u.days_unpaid > c.limit_days;
