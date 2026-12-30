INSERT INTO staging.dq_issues (run_id, source_table, source_row, rule, severity, detail)
SELECT
    %(run_id)s::text,
    'daily_production',
    sheet_row_id,
    'eggs_birds_mismatch',
    'warning',
    'batch ' || batch || ' has more eggs than birds from ' || entry_date || ' (' || eggs || ' eggs, ' || birds_start || ' birds)'
FROM (
    SELECT batch, entry_date, birds_start, eggs, sheet_row_id
    FROM staging.daily_production
) t
WHERE eggs > birds_start