-- 02_load_data.sql : loads the CSV files. Run from the repository root with psql (see README).
-- In pgAdmin you can instead right-click each table -> Import/Export Data -> choose the CSV, Header = on.
\copy customers        FROM 'data/customers.csv'        WITH (FORMAT csv, HEADER true)
\copy transactions     FROM 'data/transactions.csv'     WITH (FORMAT csv, HEADER true)
\copy sim_truth        FROM 'data/simulation_truth.csv' WITH (FORMAT csv, HEADER true)

SELECT 'customers' AS table_name, COUNT(*) AS rows_loaded FROM customers
UNION ALL SELECT 'transactions', COUNT(*) FROM transactions
UNION ALL SELECT 'sim_truth',    COUNT(*) FROM sim_truth;
