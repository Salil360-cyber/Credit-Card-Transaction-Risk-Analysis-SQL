-- 03_data_quality_checks.sql : every check should return failing_rows = 0

SELECT check_name, failing_rows, CASE WHEN failing_rows = 0 THEN 'PASS' ELSE 'FAIL' END AS result
FROM (
    SELECT 'Transactions with no matching customer' AS check_name, COUNT(*) AS failing_rows
    FROM transactions t LEFT JOIN customers c ON c.customer_id = t.customer_id
    WHERE c.customer_id IS NULL
    UNION ALL
    SELECT 'Customers with no transactions', COUNT(*)
    FROM customers c WHERE NOT EXISTS (SELECT 1 FROM transactions t WHERE t.customer_id = c.customer_id)
    UNION ALL
    SELECT 'Duplicate transaction_id', COUNT(*) - COUNT(DISTINCT transaction_id) FROM transactions
    UNION ALL
    SELECT 'Duplicate customer_id', COUNT(*) - COUNT(DISTINCT customer_id) FROM customers
    UNION ALL
    SELECT 'Missing values in key columns', COUNT(*)
    FROM transactions
    WHERE transaction_ts IS NULL OR transaction_amount IS NULL OR merchant_category IS NULL OR country IS NULL
    UNION ALL
    SELECT 'Amount of zero or less', COUNT(*) FROM transactions WHERE transaction_amount <= 0
    UNION ALL
    SELECT 'Single transaction above the customer card limit', COUNT(*)
    FROM transactions t JOIN customers c USING (customer_id) WHERE t.transaction_amount > c.card_limit
    UNION ALL
    SELECT 'Transactions outside Jan-Jun 2026', COUNT(*)
    FROM transactions WHERE transaction_ts < '2026-01-01' OR transaction_ts >= '2026-07-01'
) AS checks;

-- Shape of the data
SELECT MIN(transaction_ts)::date AS first_day, MAX(transaction_ts)::date AS last_day,
       COUNT(*) AS transactions, COUNT(DISTINCT customer_id) AS customers
FROM transactions;

SELECT transaction_status, COUNT(*) AS transactions,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_transactions
FROM transactions GROUP BY transaction_status ORDER BY transactions DESC;
