-- 01_data_quality_checks.sql
-- Run BEFORE any analysis. These are the checks referenced in the
-- resume bullet "documented ... data-quality checks". Each check below
-- is something I can point to a real number for in the interview.

-- CHECK 1: Row counts & basic sanity
SELECT
    COUNT(*)                                   AS total_rows,
    COUNT(DISTINCT transaction_id)             AS distinct_transaction_ids,
    COUNT(DISTINCT customer_id)                AS distinct_customers,
    MIN(transaction_date)                      AS min_date,
    MAX(transaction_date)                      AS max_date
FROM raw_transactions;

-- CHECK 2: Exact duplicate rows (same transaction_id appearing >1 time
-- with identical values -> likely double-posting from source system)
SELECT
    transaction_id,
    COUNT(*) AS occurrences
FROM raw_transactions
GROUP BY transaction_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC
LIMIT 20;

-- CHECK 2b: how many duplicate ROWS in total (extra copies to be removed)
SELECT
    SUM(occurrences - 1) AS extra_duplicate_rows
FROM (
    SELECT transaction_id, COUNT(*) AS occurrences
    FROM raw_transactions
    GROUP BY transaction_id
) t;

-- CHECK 3: Missing / null geography
SELECT
    COUNT(*) AS total_rows,
    SUM(CASE WHEN city IS NULL THEN 1 ELSE 0 END)  AS missing_city,
    ROUND(100.0 * SUM(CASE WHEN city IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS pct_missing_city
FROM raw_transactions;

-- CHECK 4: Negative amounts (refunds/returns) - must NOT be silently
-- dropped or silently summed into "spend" without a decision
SELECT
    COUNT(*) AS refund_rows,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM raw_transactions), 2) AS pct_of_all_rows,
    ROUND(SUM(amount), 2) AS total_refund_value
FROM raw_transactions
WHERE amount < 0;

-- CHECK 5: Referential integrity - transactions from customer_ids that
-- don't exist in the customer dimension (would break joins silently)
SELECT COUNT(*) AS orphan_transactions
FROM raw_transactions t
LEFT JOIN raw_customers c ON t.customer_id = c.customer_id
WHERE c.customer_id IS NULL;

-- CHECK 6: Date range / out-of-window transactions (e.g. future-dated rows)
SELECT COUNT(*) AS future_dated_rows
FROM raw_transactions
WHERE CAST(transaction_date AS DATE) > CURRENT_DATE;

-- CHECK 7: Extreme outliers in amount (beyond 3x IQR) - to decide whether
-- to cap/flag for the KPI layer (I chose to FLAG, not delete - see docs)
WITH stats AS (
    SELECT
        QUANTILE_CONT(amount, 0.25) AS q1,
        QUANTILE_CONT(amount, 0.75) AS q3
    FROM raw_transactions
    WHERE amount > 0
)
SELECT COUNT(*) AS high_outlier_txns
FROM raw_transactions, stats
WHERE amount > q3 + 3 * (q3 - q1);
