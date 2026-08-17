-- 02_clean_transactions_view.sql
-- Produces transactions_clean: the single cleaned table every downstream
-- analysis reads from. Cleaning decisions are deliberate and documented
-- (see docs/kpi_definitions_and_data_quality.md) so I can defend each one:
--
--   1. De-duplicate exact repeated transaction_ids (keep first occurrence
--      by transaction_id ordering) -> removes double-posted rows.
--   2. city NULLs are NOT dropped (dropping rows would understate spend) -
--      they are labeled 'Unknown' so geographic KPIs can still report
--      "X% of transactions have unknown geography" transparently.
--   3. Refund rows (amount < 0) are KEPT and explicitly flagged as
--      transaction_type = 'Refund' rather than deleted or netted silently,
--      so every KPI definition can state whether it includes refunds.

CREATE OR REPLACE VIEW transactions_clean AS
WITH deduped AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY transaction_id
            ORDER BY transaction_date
        ) AS rn
    FROM raw_transactions
)
SELECT
    transaction_id,
    customer_id,
    CAST(transaction_date AS DATE)                 AS transaction_date,
    DATE_TRUNC('month', CAST(transaction_date AS DATE)) AS transaction_month,
    category,
    channel,
    COALESCE(city, 'Unknown')                      AS city,
    COALESCE(state, 'Unknown')                      AS state,
    amount,
    CASE WHEN amount < 0 THEN 'Refund' ELSE 'Purchase' END AS transaction_type
FROM deduped
WHERE rn = 1;   -- drops the duplicate copies identified in the DQ check
