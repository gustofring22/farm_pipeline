INSERT INTO staging.dq_issues (run_id, source_table, source_row, rule, severity, detail)
SELECT
    %(run_id)s::text,
    'daily_production',
    sheet_row_id,
    'eggs_birds_mismatch',
    'warning',
    'batch ' || batch || ' has no entry from ' || (prev_date + 1) || ' to ' || (entry_date - 1)
        || ' (' || (entry_date - prev_date - 1) || ' days)'
FROM (
    SELECT batch, entry_date, sheet_row_id,
           lag(entry_date) OVER (PARTITION BY batch ORDER BY entry_date) AS prev_date
    FROM staging.daily_production
) t
WHERE entry_date - prev_date > 1
ON CONFLICT ON CONSTRAINT uq_dq_issue DO NOTHING;