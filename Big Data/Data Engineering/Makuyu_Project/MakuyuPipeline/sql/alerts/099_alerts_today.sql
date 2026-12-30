CREATE OR REPLACE VIEW marts.alerts_today AS
SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id,
       metric_value, threshold_value, unit, since_date, days_active, message
FROM (
    SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id, metric_value, threshold_value, unit, since_date, days_active, message FROM marts.alert_laying_drop
    UNION ALL
    SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id, metric_value, threshold_value, unit, since_date, days_active, message FROM marts.alert_deaths_high
    UNION ALL
    SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id, metric_value, threshold_value, unit, since_date, days_active, message FROM marts.alert_broken_high
    UNION ALL
    SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id, metric_value, threshold_value, unit, since_date, days_active, message FROM marts.alert_unpaid_overdue
    UNION ALL
    SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id, metric_value, threshold_value, unit, since_date, days_active, message FROM marts.alert_feed_low
    UNION ALL
    SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id, metric_value, threshold_value, unit, since_date, days_active, message FROM marts.alert_missing_entry
    UNION ALL
    SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id, metric_value, threshold_value, unit, since_date, days_active, message FROM marts.alert_stale_table
    UNION ALL
    SELECT as_of_date, alert_key, alert_type, severity, table_name, batch, sheet_row_id, metric_value, threshold_value, unit, since_date, days_active, message FROM marts.alert_stock_count_overdue
) u
ORDER BY CASE severity WHEN 'critical' THEN 0 ELSE 1 END, alert_type, batch NULLS LAST, sheet_row_id NULLS LAST;
