-- 04_exploration.sql : first look at the data (joins, GROUP BY, HAVING, CASE, dates)
-- Definition used everywhere: SPEND = transactions that are not Failed (a Failed payment moved no money).

-- Q1. Headline numbers
SELECT COUNT(DISTINCT t.customer_id)                                                  AS customers,
       COUNT(*)                                                                       AS transactions,
       SUM(t.transaction_amount) FILTER (WHERE t.transaction_status <> 'Failed')      AS total_spend,
       ROUND(AVG(t.transaction_amount) FILTER (WHERE t.transaction_status <> 'Failed'), 2) AS avg_transaction,
       SUM(t.transaction_amount) FILTER (WHERE t.transaction_status = 'Failed')       AS failed_amount_not_counted
FROM transactions t;

-- Q2. Spend by month (DATE_TRUNC gives a timestamp, ::date makes it a clean date)
SELECT DATE_TRUNC('month', transaction_ts)::date AS month,
       COUNT(*)                                  AS transactions,
       SUM(transaction_amount)                   AS spend
FROM transactions
WHERE transaction_status <> 'Failed'
GROUP BY 1
ORDER BY 1;

-- Q3. Spend by merchant category, with share of total
SELECT merchant_category,
       COUNT(*)                                                    AS transactions,
       SUM(transaction_amount)                                     AS spend,
       ROUND(100.0 * SUM(transaction_amount) / SUM(SUM(transaction_amount)) OVER (), 1) AS pct_of_spend
FROM transactions
WHERE transaction_status <> 'Failed'
GROUP BY merchant_category
ORDER BY spend DESC;

-- Q4. Flag rate by category: where do flagged transactions come from?
SELECT merchant_category,
       COUNT(*) FILTER (WHERE transaction_status = 'Flagged')                           AS flagged,
       COUNT(*)                                                                         AS transactions,
       ROUND(100.0 * COUNT(*) FILTER (WHERE transaction_status = 'Flagged') / COUNT(*), 2) AS flag_rate_pct
FROM transactions
GROUP BY merchant_category
ORDER BY flag_rate_pct DESC;

-- Q5. Spend by city (JOIN) and spend per customer
SELECT c.city,
       COUNT(DISTINCT c.customer_id)                  AS customers,
       SUM(t.transaction_amount)                      AS spend,
       ROUND(SUM(t.transaction_amount) / COUNT(DISTINCT c.customer_id)) AS spend_per_customer
FROM customers c
JOIN transactions t ON t.customer_id = c.customer_id
WHERE t.transaction_status <> 'Failed'
GROUP BY c.city
ORDER BY spend DESC;

-- Q6. Occupation: average income against average monthly spend
SELECT c.occupation,
       COUNT(DISTINCT c.customer_id)                                         AS customers,
       ROUND(AVG(c.monthly_income))                                          AS avg_monthly_income,
       ROUND(SUM(t.transaction_amount) / COUNT(DISTINCT c.customer_id) / 6)  AS avg_monthly_spend_per_customer
FROM customers c
JOIN transactions t ON t.customer_id = c.customer_id
WHERE t.transaction_status <> 'Failed'
GROUP BY c.occupation
ORDER BY avg_monthly_income DESC;

-- Q7. Ten biggest transactions
SELECT t.transaction_id, t.customer_id, c.customer_name, t.transaction_ts, t.merchant_category,
       t.transaction_amount, t.country, t.transaction_status
FROM transactions t JOIN customers c USING (customer_id)
ORDER BY t.transaction_amount DESC
LIMIT 10;

-- Q8. HAVING: customers who spent more than 3 lakh in six months
SELECT customer_id, COUNT(*) AS transactions, SUM(transaction_amount) AS spend
FROM transactions
WHERE transaction_status <> 'Failed'
GROUP BY customer_id
HAVING SUM(transaction_amount) > 300000
ORDER BY spend DESC;

-- Q9. KYC pending against KYC completed
SELECT c.kyc_status,
       COUNT(DISTINCT c.customer_id)                                                    AS customers,
       ROUND(SUM(t.transaction_amount) / COUNT(DISTINCT c.customer_id))                 AS spend_per_customer,
       COUNT(*) FILTER (WHERE t.transaction_status = 'Flagged')                         AS flagged_transactions,
       ROUND(100.0 * COUNT(*) FILTER (WHERE t.transaction_status = 'Flagged') / COUNT(*), 2) AS flag_rate_pct
FROM customers c JOIN transactions t USING (customer_id)
WHERE t.transaction_status <> 'Failed'
GROUP BY c.kyc_status;

-- Q10. International spend by country
SELECT country, COUNT(*) AS transactions, SUM(transaction_amount) AS spend,
       COUNT(*) FILTER (WHERE transaction_status = 'Flagged') AS flagged
FROM transactions
WHERE country <> 'India' AND transaction_status <> 'Failed'
GROUP BY country
ORDER BY spend DESC;

-- Q11. Channel mix and a CASE-based size band for each transaction
SELECT channel,
       COUNT(*) AS transactions,
       COUNT(*) FILTER (WHERE transaction_amount >= 50000)                         AS large_50k_plus,
       COUNT(*) FILTER (WHERE transaction_amount < 50000 AND transaction_amount >= 10000) AS medium_10k_to_50k,
       COUNT(*) FILTER (WHERE transaction_amount < 10000)                          AS small_under_10k
FROM transactions
GROUP BY channel
ORDER BY transactions DESC;

-- Q12. Night-time transactions (midnight to 5 am) by status
SELECT transaction_status, COUNT(*) AS night_transactions
FROM transactions
WHERE EXTRACT(HOUR FROM transaction_ts) < 5
GROUP BY transaction_status
ORDER BY night_transactions DESC;
