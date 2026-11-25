-- =====================================================================
-- CRM Sales Analysis: schema, load, clean, verify
-- Run order: this file is meant to live in ./init and run on first start.
-- Expects CSVs in /data (mounted from ./data):
--   products.csv, sales_teams.csv, accounts.csv, sales_pipeline_edited.csv
-- Export each sheet as-is from Excel (header row included).
-- =====================================================================

-- Re-runnable: drop in reverse dependency order
DROP VIEW  IF EXISTS pipeline_enriched;
DROP TABLE IF EXISTS sales_pipeline;
DROP TABLE IF EXISTS accounts;
DROP TABLE IF EXISTS sales_teams;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS stg_accounts;
DROP TABLE IF EXISTS stg_pipeline;

-- ---------------------------------------------------------------------
-- 1. Final tables
-- ---------------------------------------------------------------------
CREATE TABLE products (
    product      TEXT PRIMARY KEY,
    series       TEXT NOT NULL,
    sales_price  NUMERIC(10,2) NOT NULL
);

CREATE TABLE sales_teams (
    sales_agent      TEXT PRIMARY KEY,
    manager          TEXT NOT NULL,
    regional_office  TEXT
);

CREATE TABLE accounts (
    account           TEXT PRIMARY KEY,
    sector            TEXT,
    year_established  INTEGER,
    revenue           NUMERIC(12,2),   -- customer's annual revenue, millions USD
    employees         INTEGER,
    office_location   TEXT,
    subsidiary_of     TEXT
);

CREATE TABLE sales_pipeline (
    opportunity_id  TEXT PRIMARY KEY,
    sales_agent     TEXT NOT NULL REFERENCES sales_teams(sales_agent),
    product         TEXT NOT NULL REFERENCES products(product),
    account         TEXT REFERENCES accounts(account),   -- NULL allowed
    deal_stage      TEXT NOT NULL
                    CHECK (deal_stage IN ('Prospecting','Engaging','Won','Lost')),
    engage_date     DATE,            -- NULL for Prospecting
    close_date      DATE,            -- NULL for open deals
    close_value     NUMERIC(12,2)    -- NULL for open deals, 0 for Lost
);

CREATE INDEX idx_pipeline_agent   ON sales_pipeline(sales_agent);
CREATE INDEX idx_pipeline_stage   ON sales_pipeline(deal_stage);
CREATE INDEX idx_pipeline_account ON sales_pipeline(account);

-- ---------------------------------------------------------------------
-- 2. Staging tables (raw text, so messy CSV values never fail the load)
-- ---------------------------------------------------------------------

-- stg_accounts keeps only the first 7 columns; its COPY uses `cut` so a
-- stray trailing column in the Excel export can't break the load.
CREATE TABLE stg_accounts (
    account           TEXT,
    sector            TEXT,
    year_established  TEXT,
    revenue           TEXT,
    employees         TEXT,
    office_location   TEXT,
    subsidiary_of     TEXT
);

-- Full 14-column layout of sales_pipeline_edited.csv. Only the first 8
-- are used; the rest (helper columns from Excel) are loaded and ignored.
CREATE TABLE stg_pipeline (
    opportunity_id       TEXT,
    sales_agent          TEXT,
    product              TEXT,
    account              TEXT,
    deal_stage           TEXT,
    engage_date          TEXT,
    close_date           TEXT,
    close_value          TEXT,
    manager              TEXT,
    time_elapsed         TEXT,
    time_elapsed_edited  TEXT,
    engage_quarter       TEXT,
    close_quarter        TEXT,
    win_flag             TEXT
);

-- ---------------------------------------------------------------------
-- 3. Load CSVs (order matters for foreign keys)
-- ---------------------------------------------------------------------
COPY products       FROM '/data/products.csv'       WITH (FORMAT csv, HEADER true);
COPY sales_teams    FROM '/data/sales_teams.csv'    WITH (FORMAT csv, HEADER true);
-- Change the file names here if yours differ (FROM PROGRAM needs superuser,
-- which the init script has)
COPY stg_accounts FROM PROGRAM 'cut -d, -f1-7 /data/accounts.csv' WITH (FORMAT csv, HEADER true);
COPY stg_pipeline FROM '/data/sales_pipeline_edited.csv' WITH (FORMAT csv, HEADER true);

-- ---------------------------------------------------------------------
-- 4. Clean staging data into the final tables
-- ---------------------------------------------------------------------

-- Small helper: accepts ISO (2017-03-01), US 4-digit year (3/1/2017)
-- or US 2-digit year (3/1/17)
CREATE OR REPLACE FUNCTION parse_date_text(t TEXT) RETURNS DATE AS $$
    SELECT CASE
        WHEN NULLIF(BTRIM(t), '') IS NULL              THEN NULL
        WHEN BTRIM(t) ~ '^\d{4}-\d{2}-\d{2}'           THEN LEFT(BTRIM(t), 10)::DATE
        WHEN BTRIM(t) ~ '^\d{1,2}/\d{1,2}/\d{4}$'      THEN to_date(BTRIM(t), 'MM/DD/YYYY')
        WHEN BTRIM(t) ~ '^\d{1,2}/\d{1,2}/\d{2}$'      THEN to_date(BTRIM(t), 'MM/DD/YY')
        ELSE NULL
    END;
$$ LANGUAGE SQL IMMUTABLE;

-- 4a. accounts: trim whitespace, blanks to NULL, fix typos
INSERT INTO accounts
SELECT
    BTRIM(account),
    CASE LOWER(BTRIM(sector))
        WHEN 'technolgy' THEN 'technology'     -- typo in source
        ELSE LOWER(BTRIM(sector))
    END,
    NULLIF(BTRIM(year_established), '')::INTEGER,
    NULLIF(BTRIM(revenue), '')::NUMERIC(12,2),
    NULLIF(BTRIM(employees), '')::INTEGER,
    CASE BTRIM(office_location)
        WHEN 'Philipines' THEN 'Philippines'   -- typo in source
        ELSE NULLIF(BTRIM(office_location), '')
    END,
    NULLIF(BTRIM(subsidiary_of), '')
FROM stg_accounts
WHERE NULLIF(BTRIM(account), '') IS NOT NULL;

-- 4b. pipeline: standardize product names, parse dates, blanks to NULL
INSERT INTO sales_pipeline
SELECT
    BTRIM(opportunity_id),
    BTRIM(sales_agent),
    CASE BTRIM(product)
        WHEN 'GTXPro' THEN 'GTX Pro'           -- matches products table
        ELSE BTRIM(product)
    END,
    NULLIF(BTRIM(account), ''),
    BTRIM(deal_stage),
    parse_date_text(engage_date),
    parse_date_text(close_date),
    NULLIF(BTRIM(close_value), '')::NUMERIC(12,2)
FROM stg_pipeline
WHERE NULLIF(BTRIM(opportunity_id), '') IS NOT NULL;

-- Staging no longer needed
DROP TABLE stg_accounts;
DROP TABLE stg_pipeline;

-- ---------------------------------------------------------------------
-- 5. Analysis view: joins and derived fields in one place
-- ---------------------------------------------------------------------
CREATE VIEW pipeline_enriched AS
SELECT
    p.opportunity_id,
    p.sales_agent,
    t.manager,
    t.regional_office,
    p.product,
    pr.series,
    pr.sales_price,
    p.account,
    a.sector,
    a.office_location AS account_location,
    p.deal_stage,
    p.engage_date,
    p.close_date,
    p.close_value,
    -- 1 = won, 0 = lost, NULL = still open (ignored by AVG)
    CASE p.deal_stage WHEN 'Won' THEN 1 WHEN 'Lost' THEN 0 END AS win_flag,
    (p.close_date - p.engage_date)                              AS days_to_close,
    CASE WHEN p.engage_date IS NOT NULL
         THEN EXTRACT(YEAR FROM p.engage_date)::INT || ' Q' || EXTRACT(QUARTER FROM p.engage_date)::INT
    END AS engage_quarter,
    CASE WHEN p.close_date IS NOT NULL
         THEN EXTRACT(YEAR FROM p.close_date)::INT || ' Q' || EXTRACT(QUARTER FROM p.close_date)::INT
    END AS close_quarter
FROM sales_pipeline p
JOIN sales_teams t  ON t.sales_agent = p.sales_agent
JOIN products pr    ON pr.product    = p.product
LEFT JOIN accounts a ON a.account    = p.account;

-- ---------------------------------------------------------------------
-- 6. Verification: compare against your Excel pivots
-- Expected: 8800 rows | Won 4238 | Lost 2473 | Engaging 1589 |
--           Prospecting 500 | total closed value 10005534
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS pipeline_rows FROM sales_pipeline;

SELECT deal_stage, COUNT(*) AS deals
FROM sales_pipeline
GROUP BY deal_stage
ORDER BY deals DESC;

SELECT SUM(close_value) AS total_closed_value
FROM sales_pipeline
WHERE deal_stage = 'Won';

SELECT COUNT(*) AS deals_without_account
FROM sales_pipeline
WHERE account IS NULL;                 -- expected 1425

-- ---------------------------------------------------------------------
-- 7. Starter analysis queries (uncomment to run)
-- ---------------------------------------------------------------------

-- Win rate by agent (lowest first), closed deals only
-- SELECT sales_agent, manager,
--        COUNT(win_flag)                  AS closed_deals,
--        SUM(win_flag)                    AS wins,
--        ROUND(AVG(win_flag) * 100, 1)    AS win_rate_pct
-- FROM pipeline_enriched
-- GROUP BY sales_agent, manager
-- ORDER BY win_rate_pct;

-- Closed revenue and win rate by team
-- SELECT manager,
--        COUNT(*) FILTER (WHERE deal_stage = 'Won')   AS wins,
--        SUM(close_value)                             AS closed_revenue,
--        ROUND(AVG(win_flag) * 100, 1)                AS win_rate_pct
-- FROM pipeline_enriched
-- GROUP BY manager
-- ORDER BY closed_revenue DESC;

-- Revenue and win rate by product
-- SELECT product,
--        COUNT(win_flag)                AS closed_deals,
--        ROUND(AVG(win_flag) * 100, 1)  AS win_rate_pct,
--        SUM(close_value)               AS closed_revenue
-- FROM pipeline_enriched
-- GROUP BY product
-- ORDER BY closed_revenue DESC;

-- Closed deals per quarter (Q1 2017 is partial: closes start March 1)
-- SELECT close_quarter, COUNT(*) AS closed_deals, SUM(close_value) AS revenue
-- FROM pipeline_enriched
-- WHERE close_quarter IS NOT NULL
-- GROUP BY close_quarter
-- ORDER BY close_quarter;

-- Closed revenue by customer sector (excludes deals with no account)
-- SELECT sector, COUNT(*) AS wins, SUM(close_value) AS closed_revenue
-- FROM pipeline_enriched
-- WHERE deal_stage = 'Won' AND sector IS NOT NULL
-- GROUP BY sector
-- ORDER BY closed_revenue DESC;