CREATE OR REPLACE VIEW marts.unpaid_balances AS
SELECT 
  customer as customer,
  entry_date as sales_date,
  total_amount as amount,
  NOW()::date - entry_date::date as age_days
  
FROM staging.sales
WHERE lower(paid) IN ('no', 'false' , 'n')