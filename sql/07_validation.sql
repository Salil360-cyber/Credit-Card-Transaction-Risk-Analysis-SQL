-- 07_validation.sql : do the rules find the customers who were given risky behaviour on purpose?
-- Caution: this is a test on SIMULATED data. It shows the rules work on the patterns that were planted,
-- not that they would work on real card data.

-- V1. Planted level against the tier the rules gave
SELECT s.planted_level,
       COUNT(*)                                       AS customers,
       COUNT(*) FILTER (WHERE r.risk_tier = 'High')   AS scored_high,
       COUNT(*) FILTER (WHERE r.risk_tier = 'Medium') AS scored_medium,
       COUNT(*) FILTER (WHERE r.risk_tier = 'Low')    AS scored_low
FROM sim_truth s JOIN v_risk_scorecard r USING (customer_id)
GROUP BY s.planted_level
ORDER BY CASE s.planted_level WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;

-- V2. Precision and recall for "customer needs review" (tier High or Medium) against "planted High or Medium"
WITH x AS (
    SELECT (r.risk_tier IN ('High', 'Medium'))     AS flagged_by_rules,
           (s.planted_level IN ('High', 'Medium')) AS planted_risky
    FROM sim_truth s JOIN v_risk_scorecard r USING (customer_id)
)
SELECT COUNT(*) FILTER (WHERE flagged_by_rules AND planted_risky)       AS true_positives,
       COUNT(*) FILTER (WHERE flagged_by_rules AND NOT planted_risky)   AS false_positives,
       COUNT(*) FILTER (WHERE NOT flagged_by_rules AND planted_risky)   AS missed,
       ROUND(100.0 * COUNT(*) FILTER (WHERE flagged_by_rules AND planted_risky) / NULLIF(COUNT(*) FILTER (WHERE flagged_by_rules), 0), 1) AS precision_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE flagged_by_rules AND planted_risky) / NULLIF(COUNT(*) FILTER (WHERE planted_risky), 0), 1)    AS recall_pct
FROM x;

-- V3. Same measures if we only trusted the onboarding label (customer_risk_level in High or Medium)
WITH x AS (
    SELECT (c.customer_risk_level IN ('High', 'Medium')) AS flagged_by_label,
           (s.planted_level IN ('High', 'Medium'))       AS planted_risky
    FROM sim_truth s JOIN customers c USING (customer_id)
)
SELECT COUNT(*) FILTER (WHERE flagged_by_label AND planted_risky)       AS true_positives,
       COUNT(*) FILTER (WHERE flagged_by_label AND NOT planted_risky)   AS false_positives,
       COUNT(*) FILTER (WHERE NOT flagged_by_label AND planted_risky)   AS missed,
       ROUND(100.0 * COUNT(*) FILTER (WHERE flagged_by_label AND planted_risky) / NULLIF(COUNT(*) FILTER (WHERE flagged_by_label), 0), 1) AS precision_pct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE flagged_by_label AND planted_risky) / NULLIF(COUNT(*) FILTER (WHERE planted_risky), 0), 1)    AS recall_pct
FROM x;

-- V4. Planted High or Medium customers the rules missed, and normal customers they flagged as High
SELECT 'missed' AS kind, r.customer_id, s.planted_level, s.patterns, r.risk_score, r.risk_tier, r.risk_reasons
FROM sim_truth s JOIN v_risk_scorecard r USING (customer_id)
WHERE s.planted_level IN ('High', 'Medium') AND r.risk_tier = 'Low'
UNION ALL
SELECT 'false alarm (High tier, normal customer)', r.customer_id, s.planted_level, s.patterns, r.risk_score, r.risk_tier, r.risk_reasons
FROM sim_truth s JOIN v_risk_scorecard r USING (customer_id)
WHERE s.planted_level = 'None' AND r.risk_tier = 'High'
ORDER BY 1, 5 DESC;
