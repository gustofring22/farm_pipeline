CREATE OR REPLACE VIEW marts.sales_summary AS
SELECT
  TO_CHAR(entry_date, 'YYYY-MM') AS year_month,
  customer,
  SUM(trays)        AS trays,
  SUM(total_amount) AS revenue
FROM staging.sales
GROUP BY 1, 2
ORDER BY year_month, customer;