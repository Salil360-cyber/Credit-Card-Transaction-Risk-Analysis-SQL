-- 08_export_results.sql : writes result files into results/ (run from the repository root with psql)
\copy (SELECT * FROM v_risk_scorecard ORDER BY risk_score DESC, total_spend DESC) TO 'results/risk_scorecard.csv' WITH (FORMAT csv, HEADER true)
\copy (SELECT customer_id, customer_name, occupation, monthly_income, kyc_status, total_spend, spend_to_income, risk_score, risk_tier, risk_reasons FROM v_risk_scorecard WHERE risk_tier = 'High' ORDER BY risk_score DESC, total_spend DESC) TO 'results/high_risk_review_queue.csv' WITH (FORMAT csv, HEADER true)
