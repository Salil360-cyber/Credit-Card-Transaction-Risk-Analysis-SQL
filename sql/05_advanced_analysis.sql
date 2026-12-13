-- 05_advanced_analysis.sql : subqueries, CTEs and window functions (RANK, ROW_NUMBER, LAG, running totals, NTILE)

-- A1. Subquery: transactions above the average transaction amount (completed + flagged only)
SELECT transaction_id, customer_id, transaction_amount
FROM transactions
WHERE transaction_status <> 'Failed'
  AND transaction_amount > (SELECT AVG(transaction_amount) FROM transactions WHERE transaction_status <> 'Failed')
ORDER BY transaction_amount DESC
LIMIT 10;

-- A2. CTE: monthly spend per customer, then customers whose spend rose most from Jan to Jun
WITH monthly AS (
    SELECT customer_id,
           DATE_TRUNC('month', transaction_ts)::date AS month,
           SUM(transaction_amount)                   AS spend
    FROM transactions
    WHERE transaction_status <> 'Failed'
    GROUP BY customer_id, DATE_TRUNC('month', transaction_ts)
),
first_last AS (
    SELECT customer_id,
           MAX(spend) FILTER (WHERE month = '2026-01-01') AS jan_spend,
           MAX(spend) FILTER (WHERE month = '2026-06-01') AS jun_spend
    FROM monthly
    GROUP BY customer_id
)
SELECT customer_id, jan_spend, jun_spend, jun_spend - jan_spend AS increase
FROM first_last
WHERE jan_spend IS NOT NULL AND jun_spend IS NOT NULL
ORDER BY increase DESC
LIMIT 10;

-- A3. ROW_NUMBER: the three largest transactions of each customer, shown for the 5 biggest spenders
WITH ranked AS (
    SELECT customer_id, transaction_id, transaction_ts::date AS txn_date, merchant_category, transaction_amount,
           ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY transaction_amount DESC) AS rn
    FROM transactions
    WHERE transaction_status <> 'Failed'
),
top_spenders AS (
    SELECT customer_id FROM transactions WHERE transaction_status <> 'Failed'
    GROUP BY customer_id ORDER BY SUM(transaction_amount) DESC LIMIT 5
)
SELECT r.customer_id, r.rn, r.transaction_id, r.txn_date, r.merchant_category, r.transaction_amount
FROM ranked r JOIN top_spenders USING (customer_id)
WHERE r.rn <= 3
ORDER BY r.customer_id, r.rn;

-- A4. RANK: customers ranked by spend inside their city (ties share a rank), top 3 per city
WITH city_spend AS (
    SELECT c.city, c.customer_id, c.customer_name, SUM(t.transaction_amount) AS spend
    FROM customers c JOIN transactions t USING (customer_id)
    WHERE t.transaction_status <> 'Failed'
    GROUP BY c.city, c.customer_id, c.customer_name
),
ranked AS (
    SELECT *, RANK() OVER (PARTITION BY city ORDER BY spend DESC) AS city_rank FROM city_spend
)
SELECT city, city_rank, customer_id, customer_name, spend
FROM ranked
WHERE city_rank <= 3
ORDER BY city, city_rank
LIMIT 15;

-- A5. LAG: time since the customer's previous transaction. Many transactions within minutes is a velocity signal.
WITH gaps AS (
    SELECT customer_id, transaction_id, transaction_ts, merchant_category, transaction_amount,
           transaction_ts - LAG(transaction_ts) OVER (PARTITION BY customer_id ORDER BY transaction_ts) AS gap_since_previous
    FROM transactions
    WHERE transaction_status <> 'Failed'
)
SELECT customer_id,
       COUNT(*) FILTER (WHERE gap_since_previous <= INTERVAL '30 minutes') AS repeats_within_30_min,
       COUNT(*)                                                           AS transactions
FROM gaps
GROUP BY customer_id
HAVING COUNT(*) FILTER (WHERE gap_since_previous <= INTERVAL '30 minutes') >= 2
ORDER BY repeats_within_30_min DESC, customer_id
LIMIT 10;

-- A6. LAG on months: month-over-month change in total spend
WITH monthly AS (
    SELECT DATE_TRUNC('month', transaction_ts)::date AS month, SUM(transaction_amount) AS spend
    FROM transactions WHERE transaction_status <> 'Failed' GROUP BY 1
)
SELECT month, spend,
       LAG(spend) OVER (ORDER BY month)                                              AS previous_month,
       ROUND(100.0 * (spend - LAG(spend) OVER (ORDER BY month)) / LAG(spend) OVER (ORDER BY month), 1) AS change_pct
FROM monthly
ORDER BY month;

-- A7. Running total of spend by month (SUM as a window function) for the biggest spender
WITH top1 AS (
    SELECT customer_id FROM transactions WHERE transaction_status <> 'Failed'
    GROUP BY customer_id ORDER BY SUM(transaction_amount) DESC LIMIT 1
),
monthly AS (
    SELECT t.customer_id, DATE_TRUNC('month', t.transaction_ts)::date AS month, SUM(t.transaction_amount) AS spend
    FROM transactions t JOIN top1 USING (customer_id)
    WHERE t.transaction_status <> 'Failed'
    GROUP BY t.customer_id, DATE_TRUNC('month', t.transaction_ts)
)
SELECT customer_id, month, spend,
       SUM(spend) OVER (PARTITION BY customer_id ORDER BY month) AS running_total
FROM monthly
ORDER BY month;

-- A8. NTILE: how concentrated is spend? Share of total spend by customer quartile
WITH cust_spend AS (
    SELECT customer_id, SUM(transaction_amount) AS spend
    FROM transactions WHERE transaction_status <> 'Failed' GROUP BY customer_id
),
quartiles AS (
    SELECT *, NTILE(4) OVER (ORDER BY spend DESC) AS quartile FROM cust_spend   -- quartile 1 = highest spenders
)
SELECT quartile, COUNT(*) AS customers, SUM(spend) AS spend,
       ROUND(100.0 * SUM(spend) / SUM(SUM(spend)) OVER (), 1) AS pct_of_total_spend
FROM quartiles
GROUP BY quartile
ORDER BY quartile;

-- A9. Compare each transaction with the customer's own average (AVG as a window function)
WITH t AS (
    SELECT customer_id, transaction_id, merchant_category, transaction_amount,
           AVG(transaction_amount) OVER (PARTITION BY customer_id) AS customer_avg
    FROM transactions WHERE transaction_status <> 'Failed'
)
SELECT customer_id, COUNT(*) FILTER (WHERE transaction_amount > 3 * customer_avg) AS unusually_large_transactions
FROM t
GROUP BY customer_id
HAVING COUNT(*) FILTER (WHERE transaction_amount > 3 * customer_avg) >= 3
ORDER BY unusually_large_transactions DESC
LIMIT 10;
