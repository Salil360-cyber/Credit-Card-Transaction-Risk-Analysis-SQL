-- 01_schema.sql : creates the tables (safe to re-run: drops old copies first)
DROP VIEW  IF EXISTS v_risk_scorecard;
DROP VIEW  IF EXISTS v_customer_features;
DROP VIEW  IF EXISTS v_txn_enriched;
DROP TABLE IF EXISTS sim_truth;
DROP TABLE IF EXISTS transactions;
DROP TABLE IF EXISTS customers;

CREATE TABLE customers (
    customer_id         VARCHAR(10)  PRIMARY KEY,
    customer_name       VARCHAR(60)  NOT NULL,
    city                VARCHAR(40)  NOT NULL,
    occupation          VARCHAR(40)  NOT NULL,
    monthly_income      INTEGER      NOT NULL CHECK (monthly_income > 0),
    card_limit          INTEGER      NOT NULL CHECK (card_limit > 0),
    kyc_status          VARCHAR(10)  NOT NULL CHECK (kyc_status IN ('Completed', 'Pending')),
    customer_risk_level VARCHAR(10)  NOT NULL CHECK (customer_risk_level IN ('Low', 'Medium', 'High'))  -- label given at onboarding
);

CREATE TABLE transactions (
    transaction_id     VARCHAR(10)   PRIMARY KEY,
    customer_id        VARCHAR(10)   NOT NULL REFERENCES customers (customer_id),
    transaction_ts     TIMESTAMP     NOT NULL,
    merchant_category  VARCHAR(30)   NOT NULL,
    transaction_amount NUMERIC(12,2) NOT NULL CHECK (transaction_amount > 0),
    channel            VARCHAR(15)   NOT NULL CHECK (channel IN ('POS', 'Online', 'ATM', 'Contactless')),
    transaction_status VARCHAR(10)   NOT NULL CHECK (transaction_status IN ('Completed', 'Failed', 'Flagged')),
    country            VARCHAR(30)   NOT NULL
);

CREATE INDEX idx_txn_customer ON transactions (customer_id);
CREATE INDEX idx_txn_ts       ON transactions (transaction_ts);

-- Which customers were given risky behaviour when the data was generated.
-- Only used in 07_validation.sql to test the risk rules. Not used by the scoring itself.
CREATE TABLE sim_truth (
    customer_id   VARCHAR(10) PRIMARY KEY REFERENCES customers (customer_id),
    planted_level VARCHAR(10) NOT NULL,
    patterns      TEXT
);
