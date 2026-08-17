-- 03_monthly_spend_trends.sql
-- KPI: Net Monthly Spend = SUM(amount) including refunds (refunds are
-- negative, so they correctly reduce net spend). Gross Purchase Spend
-- excludes refunds - both are exposed so the report doesn't hide the
-- distinction (see KPI doc).

WITH monthly AS (
    SELECT
        transaction_month,
        SUM(amount)                                            AS net_spend,
        SUM(CASE WHEN transaction_type = 'Purchase' THEN amount ELSE 0 END) AS gross_purchase_spend,
        SUM(CASE WHEN transaction_type = 'Refund' THEN amount ELSE 0 END)   AS refund_value,
        COUNT(DISTINCT CASE WHEN transaction_type = 'Purchase' THEN transaction_id END) AS purchase_txns,
        COUNT(DISTINCT customer_id)                            AS active_customers
    FROM transactions_clean
    GROUP BY transaction_month
),
with_lag AS (
    SELECT
        *,
        LAG(net_spend) OVER (ORDER BY transaction_month)       AS prev_month_net_spend,
        LAG(active_customers) OVER (ORDER BY transaction_month) AS prev_month_active_customers
    FROM monthly
)
SELECT
    transaction_month,
    ROUND(net_spend, 2)             AS net_spend,
    ROUND(gross_purchase_spend, 2)  AS gross_purchase_spend,
    ROUND(refund_value, 2)          AS refund_value,
    purchase_txns,
    active_customers,
    ROUND(net_spend / NULLIF(active_customers, 0), 2) AS spend_per_active_customer,
    ROUND(
        100.0 * (net_spend - prev_month_net_spend) / NULLIF(prev_month_net_spend, 0), 2
    ) AS mom_spend_growth_pct,
    ROUND(
        100.0 * (active_customers - prev_month_active_customers) / NULLIF(prev_month_active_customers, 0), 2
    ) AS mom_active_customer_growth_pct
FROM with_lag
ORDER BY transaction_month;
