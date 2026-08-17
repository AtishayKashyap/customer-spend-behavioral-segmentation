-- 06_rfm_segmentation.sql
-- RFM (Recency, Frequency, Monetary) segmentation + a category-concentration
-- metric, computed per customer, using only "Purchase" transactions
-- (refunds excluded from Monetary/Frequency - a refund is not a purchase
-- event; this is a documented, defensible choice - see KPI doc).
--
-- Reference date = MAX(transaction_date) + 1 day, i.e. "as of the day
-- after the last transaction in the dataset". In a live system this would
-- be CURRENT_DATE, but a fixed historical snapshot is required for a
-- reproducible, static dataset.

CREATE OR REPLACE VIEW customer_rfm AS
WITH ref_date AS (
    SELECT MAX(transaction_date) + INTERVAL 1 DAY AS as_of_date
    FROM transactions_clean
),
customer_category_spend AS (
    SELECT
        customer_id,
        category,
        SUM(amount) AS category_spend
    FROM transactions_clean
    WHERE transaction_type = 'Purchase'
    GROUP BY customer_id, category
),
top_category AS (
    -- each customer's single largest category by spend, and what % of
    -- their total spend it represents (concentration ratio)
    SELECT
        customer_id,
        category AS top_category,
        category_spend AS top_category_spend,
        ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY category_spend DESC) AS rn
    FROM customer_category_spend
),
base AS (
    SELECT
        t.customer_id,
        MAX(t.transaction_date)                                      AS last_purchase_date,
        COUNT(DISTINCT t.transaction_id)                              AS frequency,
        SUM(t.amount)                                                 AS monetary,
        DATE_DIFF('day', MAX(t.transaction_date), r.as_of_date)       AS recency_days
    FROM transactions_clean t, ref_date r
    WHERE t.transaction_type = 'Purchase'
    GROUP BY t.customer_id, r.as_of_date
),
scored AS (
    SELECT
        b.customer_id,
        b.recency_days,
        b.frequency,
        ROUND(b.monetary, 2) AS monetary,
        tc.top_category,
        ROUND(100.0 * tc.top_category_spend / b.monetary, 2) AS top_category_pct_of_spend,
        -- NTILE(5): 5 = best score. Recency is inverted (fewer days = better).
        NTILE(5) OVER (ORDER BY b.recency_days DESC) AS r_score,
        NTILE(5) OVER (ORDER BY b.frequency ASC)     AS f_score,
        NTILE(5) OVER (ORDER BY b.monetary ASC)      AS m_score
    FROM base b
    JOIN top_category tc ON tc.customer_id = b.customer_id AND tc.rn = 1
)
SELECT
    customer_id,
    recency_days,
    frequency,
    monetary,
    top_category,
    top_category_pct_of_spend,
    r_score, f_score, m_score,
    (r_score + f_score + m_score) AS rfm_total_score,
    -- Segment logic: evaluated in priority order (first match wins).
    -- Thresholds documented in docs/kpi_definitions_and_data_quality.md
    CASE
        WHEN r_score <= 2 AND f_score <= 2                      THEN 'Potentially Inactive'
        WHEN m_score = 5 AND r_score >= 4                       THEN 'High-Value'
        WHEN f_score = 5                                        THEN 'Frequent Buyer'
        WHEN top_category_pct_of_spend >= 60                    THEN 'Category-Concentrated'
        ELSE 'Standard'
    END AS rfm_segment
FROM scored;

-- Segment summary (what goes into the Power BI segment overview page)
SELECT
    rfm_segment,
    COUNT(*)                                    AS num_customers,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_customers,
    ROUND(AVG(monetary), 2)                     AS avg_monetary,
    ROUND(AVG(frequency), 2)                    AS avg_frequency,
    ROUND(AVG(recency_days), 1)                 AS avg_recency_days,
    ROUND(SUM(monetary), 2)                     AS segment_total_spend,
    ROUND(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 2) AS pct_of_total_spend
FROM customer_rfm
GROUP BY rfm_segment
ORDER BY segment_total_spend DESC;
