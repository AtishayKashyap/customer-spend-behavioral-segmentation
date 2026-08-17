-- 04_category_performance_ranking.sql
-- KPI: Category rank BY MONTH by net spend, using DENSE_RANK so tied
-- months don't skip ranks (defensible choice vs RANK - documented).
-- Also computes each category's MoM spend change with LAG(), partitioned
-- by category so the "previous month" is that category's own prior month.

WITH category_monthly AS (
    SELECT
        transaction_month,
        category,
        SUM(amount)                              AS category_net_spend,
        COUNT(DISTINCT transaction_id)            AS category_txns,
        COUNT(DISTINCT customer_id)               AS category_customers
    FROM transactions_clean
    WHERE transaction_type = 'Purchase'   -- ranking is on gross purchase behavior
    GROUP BY transaction_month, category
),
ranked AS (
    SELECT
        *,
        DENSE_RANK() OVER (
            PARTITION BY transaction_month
            ORDER BY category_net_spend DESC
        ) AS category_rank_in_month,
        LAG(category_net_spend) OVER (
            PARTITION BY category ORDER BY transaction_month
        ) AS prev_month_category_spend
    FROM category_monthly
)
SELECT
    transaction_month,
    category,
    ROUND(category_net_spend, 2) AS category_net_spend,
    category_txns,
    category_customers,
    category_rank_in_month,
    ROUND(
        100.0 * (category_net_spend - prev_month_category_spend) / NULLIF(prev_month_category_spend, 0), 2
    ) AS category_mom_growth_pct
FROM ranked
ORDER BY transaction_month, category_rank_in_month;

-- Overall (all-time) category leaderboard - simpler RANK() example
-- for a quick "what are our top categories" view
WITH overall AS (
    SELECT
        category,
        SUM(amount) AS total_net_spend,
        COUNT(DISTINCT transaction_id) AS total_txns
    FROM transactions_clean
    WHERE transaction_type = 'Purchase'
    GROUP BY category
)
SELECT
    category,
    ROUND(total_net_spend, 2) AS total_net_spend,
    total_txns,
    RANK() OVER (ORDER BY total_net_spend DESC) AS overall_rank
FROM overall
ORDER BY overall_rank;
