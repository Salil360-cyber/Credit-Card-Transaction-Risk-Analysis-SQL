-- 06_risk_scoring.sql : a transparent, rule-based risk score for every customer (0 to 100)
--
-- Rule                              Trigger (per customer over the 6 months)            Points
-- 1 Spend against income            avg monthly spend / monthly income >= 1.0            25
--                                   ... >= 0.7                                           12
-- 2 Flagged transactions            4 or more flagged, or 5%+ of transactions flagged    25
--                                   2 or 3 flagged                                       12
-- 3 International spend             30%+ of spend outside India                          10
--                                   15%+                                                  4
-- 4 Risky categories                45%+ of spend in Crypto, Cash Withdrawal, Gaming     15
--                                   30%+                                                  7
-- 5 Rapid repeat transactions       4+ transactions within 30 minutes of the previous    15
--                                   2 or 3                                                8
-- 6 KYC pending                     KYC not completed                                    10
--
-- Tier: High = 50 and above, Medium = 25 to 49, Low = below 25.
-- Spend ignores Failed payments. Thresholds are judgement calls, kept in one place (the CASE blocks below).
-- The share-based thresholds (rules 3 and 4) sit near the 90th and 95th percentile of all customers, so only
-- unusual behaviour scores points. They were set from the customers' own distribution, not from the planted labels.

-- Step 1: every non-failed transaction with the time of the customer's previous one (LAG)
CREATE OR REPLACE VIEW v_txn_enriched AS
SELECT t.*,
       LAG(t.transaction_ts) OVER (PARTITION BY t.customer_id ORDER BY t.transaction_ts) AS previous_txn_ts
FROM transactions t
WHERE t.transaction_status <> 'Failed';

-- Step 2: one row per customer with the behaviour measures
CREATE OR REPLACE VIEW v_customer_features AS
WITH period AS (
    SELECT (MAX(transaction_ts)::date - MIN(transaction_ts)::date + 1) / 30.4375 AS months FROM transactions
)
SELECT c.customer_id, c.customer_name, c.city, c.occupation, c.monthly_income, c.kyc_status, c.customer_risk_level,
       COUNT(e.transaction_id)                                                              AS transactions,
       COALESCE(SUM(e.transaction_amount), 0)                                               AS total_spend,
       ROUND(COALESCE(SUM(e.transaction_amount), 0) / p.months, 0)                          AS avg_monthly_spend,
       ROUND(COALESCE(SUM(e.transaction_amount), 0) / p.months / c.monthly_income, 2)       AS spend_to_income,
       COUNT(*) FILTER (WHERE e.transaction_status = 'Flagged')                             AS flagged_count,
       ROUND(COUNT(*) FILTER (WHERE e.transaction_status = 'Flagged')::numeric / NULLIF(COUNT(e.transaction_id), 0), 3) AS flagged_share,
       ROUND(COALESCE(SUM(e.transaction_amount) FILTER (WHERE e.country <> 'India'), 0) / NULLIF(SUM(e.transaction_amount), 0), 3) AS intl_spend_share,
       ROUND(COALESCE(SUM(e.transaction_amount) FILTER (WHERE e.merchant_category IN ('Crypto', 'Cash Withdrawal', 'Online Gaming')), 0)
             / NULLIF(SUM(e.transaction_amount), 0), 3)                                     AS risky_category_share,
       COUNT(*) FILTER (WHERE e.previous_txn_ts IS NOT NULL
                          AND e.transaction_ts - e.previous_txn_ts <= INTERVAL '30 minutes') AS rapid_repeat_count
FROM customers c
CROSS JOIN period p
LEFT JOIN v_txn_enriched e ON e.customer_id = c.customer_id
GROUP BY c.customer_id, c.customer_name, c.city, c.occupation, c.monthly_income, c.kyc_status, c.customer_risk_level, p.months;

-- Step 3: points, total score, tier, and the reasons in words
CREATE OR REPLACE VIEW v_risk_scorecard AS
WITH pts AS (
    SELECT f.*,
           CASE WHEN spend_to_income >= 1.0 THEN 25 WHEN spend_to_income >= 0.7 THEN 12 ELSE 0 END                AS pts_income,
           CASE WHEN flagged_count >= 4 OR flagged_share >= 0.05 THEN 25 WHEN flagged_count >= 2 THEN 12 ELSE 0 END AS pts_flagged,
           CASE WHEN COALESCE(intl_spend_share, 0) >= 0.30 THEN 10 WHEN COALESCE(intl_spend_share, 0) >= 0.15 THEN 4 ELSE 0 END AS pts_international,
           CASE WHEN COALESCE(risky_category_share, 0) >= 0.45 THEN 15 WHEN COALESCE(risky_category_share, 0) >= 0.30 THEN 7 ELSE 0 END AS pts_risky_category,
           CASE WHEN rapid_repeat_count >= 4 THEN 15 WHEN rapid_repeat_count >= 2 THEN 8 ELSE 0 END               AS pts_rapid,
           CASE WHEN kyc_status = 'Pending' THEN 10 ELSE 0 END                                                    AS pts_kyc
    FROM v_customer_features f
)
SELECT p.*,
       pts_income + pts_flagged + pts_international + pts_risky_category + pts_rapid + pts_kyc AS risk_score,
       CASE WHEN pts_income + pts_flagged + pts_international + pts_risky_category + pts_rapid + pts_kyc >= 50 THEN 'High'
            WHEN pts_income + pts_flagged + pts_international + pts_risky_category + pts_rapid + pts_kyc >= 25 THEN 'Medium'
            ELSE 'Low' END AS risk_tier,
       CASE WHEN pts_income + pts_flagged + pts_international + pts_risky_category + pts_rapid + pts_kyc >= 50 THEN 'Immediate review'
            WHEN pts_income + pts_flagged + pts_international + pts_risky_category + pts_rapid + pts_kyc >= 25 THEN 'Manual review suggested'
            ELSE 'No action' END AS review_recommendation,
       CONCAT_WS('; ',
           CASE WHEN pts_income > 0 THEN 'spend is ' || spend_to_income || 'x monthly income' END,
           CASE WHEN pts_flagged > 0 THEN flagged_count || ' flagged transactions' END,
           CASE WHEN pts_international > 0 THEN ROUND(intl_spend_share * 100) || '% of spend abroad' END,
           CASE WHEN pts_risky_category > 0 THEN ROUND(risky_category_share * 100) || '% in crypto/cash/gaming' END,
           CASE WHEN pts_rapid > 0 THEN rapid_repeat_count || ' rapid repeat transactions' END,
           CASE WHEN pts_kyc > 0 THEN 'KYC pending' END) AS risk_reasons
FROM pts p;

-- R1. How many customers fall in each tier
SELECT risk_tier, COUNT(*) AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_customers,
       SUM(total_spend) AS spend
FROM v_risk_scorecard
GROUP BY risk_tier
ORDER BY CASE risk_tier WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;

-- R2. The review queue: highest scores first
SELECT customer_id, customer_name, occupation, monthly_income, kyc_status, total_spend, spend_to_income,
       risk_score, risk_tier, risk_reasons
FROM v_risk_scorecard
ORDER BY risk_score DESC, total_spend DESC
LIMIT 15;

-- R3. Which rules fire most often
SELECT 'Spend against income' AS rule, COUNT(*) FILTER (WHERE pts_income > 0) AS customers_triggered FROM v_risk_scorecard
UNION ALL SELECT 'Flagged transactions',   COUNT(*) FILTER (WHERE pts_flagged > 0)       FROM v_risk_scorecard
UNION ALL SELECT 'International spend',    COUNT(*) FILTER (WHERE pts_international > 0) FROM v_risk_scorecard
UNION ALL SELECT 'Risky categories',       COUNT(*) FILTER (WHERE pts_risky_category > 0) FROM v_risk_scorecard
UNION ALL SELECT 'Rapid repeat transactions', COUNT(*) FILTER (WHERE pts_rapid > 0)      FROM v_risk_scorecard
UNION ALL SELECT 'KYC pending',            COUNT(*) FILTER (WHERE pts_kyc > 0)           FROM v_risk_scorecard
ORDER BY customers_triggered DESC;

-- R4. The onboarding risk label against the behaviour-based tier
SELECT customer_risk_level AS onboarding_label,
       COUNT(*) FILTER (WHERE risk_tier = 'High')   AS tier_high,
       COUNT(*) FILTER (WHERE risk_tier = 'Medium') AS tier_medium,
       COUNT(*) FILTER (WHERE risk_tier = 'Low')    AS tier_low
FROM v_risk_scorecard
GROUP BY customer_risk_level
ORDER BY CASE customer_risk_level WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;

-- R5. KYC pending customers who are in the High or Medium tier
SELECT customer_id, customer_name, monthly_income, total_spend, risk_score, risk_tier, risk_reasons
FROM v_risk_scorecard
WHERE kyc_status = 'Pending' AND risk_tier IN ('High', 'Medium')
ORDER BY risk_score DESC;
