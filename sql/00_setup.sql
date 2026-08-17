-- 00_setup.sql
-- Loads the raw CSVs as DuckDB views. Kept as VIEWs (not tables) so the raw
-- files stay the single source of truth and every downstream query is
-- reproducible from scratch by re-running this file.

-- {{DATA_DIR}} is substituted by run_pipeline.py with the real absolute
-- path to the data/ folder on whatever machine this runs on - kept as a
-- placeholder here so this .sql file itself has no machine-specific path.
CREATE OR REPLACE VIEW raw_transactions AS
    SELECT * FROM read_csv_auto('{{DATA_DIR}}/transactions.csv');

CREATE OR REPLACE VIEW raw_customers AS
    SELECT * FROM read_csv_auto('{{DATA_DIR}}/customers.csv');
