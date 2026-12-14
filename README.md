# Credit Card Transaction Risk Analysis (SQL)

A PostgreSQL project on a simulated credit card portfolio: explore spend, then build a transparent rule-based risk score that points a review team to the customers who need a closer look.

> **Data note:** all data is simulated. `scripts/generate_data.py` creates 300 customers and 5,735 transactions (Jan to Jun 2026, amounts in rupees) with a fixed seed. About 17% of customers were given risky behaviour on purpose so the rules have something to find. Names and IDs are fictional.

![Overview](docs/risk_overview.png)

> **How this was built:** with AI assistance. AI tools (such as Claude, ChatGPT or Gemini) helped with the code, formulas, data and documentation. Author: Salil Gokhale.

## Problem
A card issuer wants to know which customers deserve a manual review. The signals sit in two tables: who the customer is (income, KYC status, onboarding risk label) and what they did (amount, category, country, time, status). The questions:
1. How is spend spread across months, categories, cities and customers?
2. Whose spending does not fit their income, and who has flagged, foreign, risky-category or rapid-fire transactions?
3. Can these signals be combined into a clear score, with the reasons written out for each customer?
4. Do the rules find the customers who really behave badly, and do they beat the onboarding risk label?

## What is in the repo
| File | What it does |
|---|---|
| `sql/01_schema.sql` | Tables, primary and foreign keys, CHECK constraints, indexes |
| `sql/02_load_data.sql` | Loads the CSV files with `\copy` |
| `sql/03_data_quality_checks.sql` | 8 checks (orphans, duplicates, nulls, limits, dates), all PASS |
| `sql/04_exploration.sql` | 12 queries: JOIN, GROUP BY, HAVING, FILTER, dates, CASE-style bands |
| `sql/05_advanced_analysis.sql` | Subquery, CTEs, ROW_NUMBER, RANK, LAG, running total, NTILE, AVG as window |
| `sql/06_risk_scoring.sql` | Three views and the risk scorecard (0 to 100) with reasons |
| `sql/07_validation.sql` | Tests the score against the planted behaviour |
| `sql/08_export_results.sql` | Writes `results/risk_scorecard.csv` and `results/high_risk_review_queue.csv` |
| `scripts/` | Data generator, chart script and `run_all.sh` |

## How the risk score works
Six rules, each with points, add up to a score from 0 to 100. Spend ignores Failed payments.

| Rule | Trigger over the six months | Points |
|---|---|---|
| Spend against income | average monthly spend is 1.0x income or more (0.7x or more) | 25 (12) |
| Flagged transactions | 4+ flagged, or 5%+ of transactions (2 or 3 flagged) | 25 (12) |
| International spend | 30%+ of spend outside India (15%+) | 10 (4) |
| Risky categories | 45%+ of spend in crypto, cash withdrawal, online gaming (30%+) | 15 (7) |
| Rapid repeats | 4+ transactions within 30 minutes of the previous one (2 or 3), found with `LAG` | 15 (8) |
| KYC pending | KYC not completed | 10 |

**Tiers:** High = 50 or more, Medium = 25 to 49, Low = below 25. Every customer also gets a `risk_reasons` text, for example *"spend is 2.31x monthly income; 10 flagged transactions; 62% of spend abroad; KYC pending"*.

The share-based thresholds sit near the 90th and 95th percentile of all customers, so only unusual behaviour earns points. They were set from the customers' own distribution, not from the planted labels.

## Results
| Finding | Number |
|---|---|
| Customers / transactions | 300 / 5,735 (Completed 95.8%, Flagged 2.1%, Failed 2.1%) |
| Total spend (not Failed) | 3.72 crore; the top quarter of customers make 66.9% of it |
| Flag rate by category | Cash withdrawal, online gaming and crypto about 6% each; travel 0% |
| KYC pending customers (23) | Flag rate 6.5% against 1.7% for KYC completed; spend per customer 2.2x higher |
| Risk tiers | High 21 customers (7.0%, 38% of spend), Medium 25, Low 254 |
| Onboarding label vs behaviour | Of 34 customers labelled High at onboarding, 1 is High on behaviour and 28 are Low. 10 of 172 labelled Low are High on behaviour |

### Validation against the planted behaviour
| Planted | Customers | Scored High | Scored Medium | Scored Low |
|---|---|---|---|---|
| High | 22 | 21 | 1 | 0 |
| Medium | 30 | 0 | 12 | 18 |
| None (normal) | 248 | 0 | 12 | 236 |

Treating Medium and High tiers as "needs review":

| Method | Precision | Recall |
|---|---|---|
| Behaviour score (this project) | 73.9% | 65.4% |
| Onboarding label only (High or Medium) | 20.3% | 50.0% |

All 22 strongly risky customers were found, and no normal customer reached the High tier. The 18 missed customers are planted at a mild level (a single weak pattern), and 12 normal customers landed in Medium. This test is on simulated data with patterns I planted, so it shows the rules work on those patterns, not that they would work on real card data.

## Run it
You need PostgreSQL and Python.
```bash
pip install -r requirements.txt
python scripts/generate_data.py          # rebuilds the CSV files (same data every time)
bash scripts/run_all.sh                  # creates the database cc_risk_analysis and runs sql/01 to 08
python scripts/make_chart.py             # redraws docs/risk_overview.png
```
`run_all.sh` uses the standard `PGHOST`, `PGPORT`, `PGUSER` and `PGPASSWORD` settings. To work in pgAdmin instead, create a database, run `01_schema.sql` in the Query Tool, import each CSV with right-click on the table, Import/Export Data (header on), then run the other files. The `\copy` lines in `02` and `08` work in `psql` only.

Tested on PostgreSQL 16.

## Limitations
- Simulated data. The share of flagged transactions (2.1%) is realistic for an exercise but the whole portfolio is small.
- The score is rule-based, with thresholds chosen by judgement. A real team would tune them with analyst feedback and add a trained model.
- Validation uses patterns I planted, so the 73.9% and 65.4% are not real-world accuracy.
- Spend counts Flagged transactions as spend because the data does not say whether they were later reversed.
- Foreign amounts are stored as rupee equivalents. There is no currency conversion.

**Skills shown:** PostgreSQL, joins, aggregation, FILTER, CTEs, subqueries, window functions (ROW_NUMBER, RANK, LAG, NTILE, running totals), views, data quality checks, rule-based scoring, validation.
