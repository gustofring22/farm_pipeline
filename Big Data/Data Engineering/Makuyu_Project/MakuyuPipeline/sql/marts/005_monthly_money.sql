CREATE OR REPLACE VIEW marts.monthly_money AS
WITH money_out AS (
    SELECT
        TO_CHAR(entry_date, 'YYYY-MM') AS year_month,
        SUM(amount_kes)                AS money_out
    FROM staging.ledger
    WHERE lower(trim(direction)) = 'money out'
    GROUP BY 1
),
money_in AS (
    SELECT
        TO_CHAR(entry_date, 'YYYY-MM') AS year_month,
        SUM(amount_kes)                AS money_in
    FROM staging.ledger
    WHERE lower(trim(direction)) = 'money in'
    GROUP BY 1
),
total_sales AS (
    SELECT
        TO_CHAR(entry_date, 'YYYY-MM') AS year_month,
        SUM(trays * price_per_tray)    AS total_sales
    FROM staging.sales
    GROUP BY 1
),
total_money_in AS (
    SELECT
        COALESCE(m.year_month, s.year_month)                       AS year_month,
        COALESCE(s.total_sales, 0)                                 AS total_sales,
        COALESCE(m.money_in, 0)                                    AS other_income,
        ROUND(COALESCE(s.total_sales, 0) + COALESCE(m.money_in, 0), 2) AS total_income
    FROM money_in m
    FULL OUTER JOIN total_sales s ON s.year_month = m.year_month
),
months AS (
    SELECT TO_CHAR(d, 'YYYY-MM') AS year_month
    FROM generate_series(
        (SELECT date_trunc('month', MIN(entry_date)) FROM (SELECT entry_date FROM staging.ledger UNION ALL SELECT entry_date FROM staging.sales) x),
        (SELECT date_trunc('month', MAX(entry_date)) FROM (SELECT entry_date FROM staging.ledger UNION ALL SELECT entry_date FROM staging.sales) x),
        interval '1 month'
    ) AS d
)
SELECT
    mo.year_month,
    COALESCE(t.total_sales, 0)                                             AS total_sales,
    COALESCE(t.other_income, 0)                                            AS other_income,
    COALESCE(t.total_income, 0)                                            AS total_income,
    COALESCE(o.money_out, 0)                                               AS total_costs,
    ROUND(COALESCE(t.total_income, 0) - COALESCE(o.money_out, 0), 2)       AS net_profit
FROM months mo
LEFT JOIN total_money_in t ON t.year_month = mo.year_month
LEFT JOIN money_out      o ON o.year_month = mo.year_month
ORDER BY mo.year_month;