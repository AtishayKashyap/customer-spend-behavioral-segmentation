-- 05_channel_and_geo_trends.sql
-- Transaction channel mix and geographic (city/state) spend distribution.

-- Channel performance
SELECT
    channel,
    COUNT(DISTINCT transaction_id)            AS txns,
    COUNT(DISTINCT customer_id)               AS customers,
    ROUND(SUM(amount), 2)                     AS net_spend,
    ROUND(SUM(amount) / COUNT(DISTINCT transaction_id), 2) AS avg_txn_value,
    ROUND(100.0 * COUNT(DISTINCT transaction_id) /
        SUM(COUNT(DISTINCT transaction_id)) OVER (), 2)    AS pct_of_txns
FROM transactions_clean
WHERE transaction_type = 'Purchase'
GROUP BY channel
ORDER BY net_spend DESC;

-- Geographic (state-level) spend distribution, with % of national spend
WITH geo AS (
    SELECT
        state,
        COUNT(DISTINCT transaction_id) AS txns,
        COUNT(DISTINCT customer_id)    AS customers,
        SUM(amount)                    AS net_spend
    FROM transactions_clean
    WHERE transaction_type = 'Purchase'
    GROUP BY state
)
SELECT
    state,
    txns,
    customers,
    ROUND(net_spend, 2) AS net_spend,
    ROUND(100.0 * net_spend / SUM(net_spend) OVER (), 2) AS pct_of_total_spend,
    RANK() OVER (ORDER BY net_spend DESC) AS state_rank
FROM geo
ORDER BY state_rank;

-- City-level top 10 by spend
SELECT
    city,
    COUNT(DISTINCT transaction_id) AS txns,
    ROUND(SUM(amount), 2) AS net_spend,
    ROUND(SUM(amount) / COUNT(DISTINCT transaction_id), 2) AS avg_txn_value
FROM transactions_clean
WHERE transaction_type = 'Purchase' AND city <> 'Unknown'
GROUP BY city
ORDER BY net_spend DESC
LIMIT 10;
