# KPI Definitions, Data Quality Checks & Analytical Limitations
### Customer Spend & Behavioral Segmentation Analytics

This is the documentation referenced by the resume bullet: *"Delivered a Power
BI report with documented KPI definitions, data-quality checks, business
recommendations, and analytical limitations."* Every number below comes from
actually running the SQL against the dataset — nothing is invented.

---

## 1. Dataset

- **Source**: synthetic, anonymized transaction data I generated myself to mimic
  a mid-size retail/e-commerce business (I built the generator — see
  `data/generate_data.py` — with a fixed random seed so it's 100% reproducible).
- **Grain**: one row = one transaction (`transaction_id`).
- **Volume**: 51,085 raw transaction rows → **50,882** after cleaning; **2,420**
  distinct customers who transacted; 2,500 customers in the dimension table
  (80 never transacted — plausible signed-up-but-inactive customers).
- **Time window**: 2024-01-01 to 2025-06-28 (18 months).

If asked "is this real data?" — **answer honestly**: it's synthetic data I
generated with realistic, skewed distributions (not uniform random) so the
SQL and segmentation logic would behave the way real transaction data does.
I did this because I don't have access to a live company dataset, and I
wanted every downstream number to be genuinely derived, not fabricated.

## 2. Data Quality Checks (run before any analysis, see `sql/01_data_quality_checks.sql`)

| Check | Result | Decision |
|---|---|---|
| Exact duplicate `transaction_id`s | 203 extra rows (0.40% of raw rows) | Deduplicated using `ROW_NUMBER() OVER (PARTITION BY transaction_id ORDER BY transaction_date)`, kept `rn = 1` |
| Missing `city` | 778 rows (1.52%) | Not dropped — recoded to `'Unknown'` so geographic KPIs stay transparent about coverage instead of silently losing spend |
| Refund / negative-amount rows | 393 rows (0.77% of rows), –₹485,258 total value | Kept and explicitly flagged `transaction_type = 'Refund'`; excluded from Frequency/Monetary in RFM (a refund isn't a purchase event) but included in **Net Spend** KPIs |
| Orphan transactions (customer_id not in dimension table) | 0 | No action needed |
| Future-dated transactions | 0 | No action needed |
| Extreme high-value outliers (> Q3 + 3×IQR) | 1,400 rows (~2.7%) | **Flagged, not deleted** — expected given Electronics has a much higher average order value than Grocery; deleting would bias category KPIs. Documented as a known driver of variance, not treated as bad data. |

## 3. KPI Definitions

| KPI | Definition | Includes refunds? |
|---|---|---|
| **Net Spend** | `SUM(amount)` for a period/segment | Yes (refunds are negative, so they correctly reduce net spend) |
| **Gross Purchase Spend** | `SUM(amount)` where `transaction_type = 'Purchase'` | No |
| **Active Customers (month)** | `COUNT(DISTINCT customer_id)` with ≥1 transaction that month | — |
| **MoM Spend Growth %** | `(this_month_net_spend − prev_month_net_spend) / prev_month_net_spend × 100`, via `LAG()` over month | — |
| **Category Rank (month)** | `DENSE_RANK()` of categories by net purchase spend within each month | — |
| **Recency (days)** | Days between a customer's last purchase and the "as-of" date (`MAX(transaction_date) + 1 day` in this static dataset; would be `CURRENT_DATE` in a live system) | Purchases only |
| **Frequency** | Count of distinct **purchase** transactions per customer over the full window | Purchases only |
| **Monetary** | `SUM(amount)` of purchase transactions per customer | Purchases only |
| **RFM Score** | `NTILE(5)` on each of R (inverted — fewer days = higher score), F, M → scores 1 (worst) to 5 (best) | — |
| **Category Concentration %** | A customer's spend in their single largest category ÷ their total spend | — |

## 4. RFM Segment Logic (evaluated in priority order — first match wins)

```
IF r_score <= 2 AND f_score <= 2         → Potentially Inactive
ELIF m_score = 5 AND r_score >= 4        → High-Value
ELIF f_score = 5                         → Frequent Buyer
ELIF top_category_pct_of_spend >= 60     → Category-Concentrated
ELSE                                     → Standard
```

**Why this order / these thresholds (be ready to defend):**
- "Potentially Inactive" is checked *first* because a customer who hasn't
  bought recently and rarely bought at all shouldn't be miscounted as
  "High-Value" just because of one large historical purchase.
- Quintile-based scoring (`NTILE(5)`) is used instead of fixed rupee
  thresholds because it's self-adjusting to the actual distribution of this
  customer base, rather than an arbitrary number I picked.
- 60% concentration threshold for "Category-Concentrated" is a judgment
  call — a genuinely defensible one, but I should say so plainly if asked
  "why 60 and not 50 or 70": it's the point at which a customer's spend is
  clearly dominated by one category rather than merely tilted toward it.

## 5. Actual Results (from this run of the pipeline)

**Monthly trend (first & last 3 months):**
| Month | Net Spend (₹) | Active Customers | MoM Spend Growth % |
|---|---|---|---|
| 2024-01 | 10,68,417 | 239 | — |
| 2024-02 | 18,55,084 | 439 | 73.63% |
| 2024-03 | 27,83,305 | 664 | 50.04% |
| 2025-04 | 95,24,449 | 1,643 | 48.35% |
| 2025-05 | 96,42,053 | 1,653 | 1.23% |
| 2025-06 | 92,24,580 | 1,644 | –4.33% |

The early months show high MoM growth mechanically — it's a **ramp-up
artifact of the synthetic customer signup schedule** (signups are
staggered across the first ~200 days), not a real business trend. This is
exactly the kind of thing I'd flag as a limitation, not sell as a "growth
story."

**Category leaderboard (overall):**
Electronics leads at ₹4.29 Cr total net spend (highest despite not having
the most transactions — Grocery has more transactions but far lower
average order value), followed by Home & Kitchen, Apparel, Grocery, Sports
& Outdoors, Beauty, Books & Media.

**Channel mix:** Online App is the largest channel by both transactions
(34.1%) and spend, followed by Website, In-Store, then Marketplace.

**Geography:** Maharashtra leads with 26.7% of total spend, followed by
Delhi (16.2%) and Karnataka (13.2%) — this directly reflects the
population-weighted city sampling used to generate the data (Mumbai/Pune
are the largest weighted cities), which I should say plainly if asked why.

**RFM segments (2,420 customers):**
| Segment | # Customers | % of Customers | Avg Monetary (₹) | % of Total Spend |
|---|---|---|---|---|
| High-Value | 345 | 14.3% | 1,38,736 | 44.98% |
| Standard | 607 | 25.1% | 31,317 | 17.86% |
| Category-Concentrated | 602 | 24.9% | 31,111 | 17.60% |
| Frequent Buyer | 172 | 7.1% | 85,560 | 13.83% |
| Potentially Inactive | 693 | 28.7% | 8,793 | 5.73% |

The headline finding — **14.3% of customers (High-Value) drive ~45% of
total spend** — is a real Pareto-style pattern that emerged from the
simulation's built-in customer heterogeneity, not something I hand-picked.

## 6. Business Recommendations (grounded in the numbers above, not invented)

1. **Protect the High-Value segment (45% of spend, 14% of customers).**
   Their average recency is only ~4 days, so they're currently engaged —
   the risk is retention, not reactivation. A loyalty/early-access program
   targeted at this segment protects a disproportionate share of revenue.
2. **28.7% of customers are "Potentially Inactive"** (avg recency ~111
   days) but still represent 5.7% of historical spend — a plausible
   win-back campaign target, sized modestly and honestly (this is *not* a
   "huge missed opportunity" claim — it's a small, defined at-risk pool).
3. **Category-Concentrated customers (24.9%) buy almost exclusively from
   one category.** Cross-sell campaigns (e.g., a Grocery-concentrated
   customer offered a Home & Kitchen bundle) are a natural lever — but I'd
   flag this needs a controlled test, not a guaranteed lift, since I have
   no experiment showing cross-sell actually converts this population.
4. **Electronics is the top category by spend but not by transaction count**
   — pricing/AOV, not purchase frequency, drives its lead. Any
   category-growth strategy needs to distinguish "more transactions" from
   "higher basket value" as separate levers.

## 7. Analytical Limitations (be upfront about these)

- **Synthetic data**: distributions were designed by me to be realistic
  (skewed categories, long-tail customer value, staggered signups), not
  drawn from an actual company. Absolute numbers are illustrative; the
  *methodology* (SQL patterns, RFM logic, KPI definitions) is what
  transfers to a real dataset.
- **No causal claims**: recommendations above are framed as testable
  hypotheses, not proven outcomes, because there's no experiment/control
  group in this dataset.
- **RFM thresholds are a judgment call**: quintile boundaries and the 60%
  concentration cutoff are reasonable but not the only valid choice —
  a different analyst could set them differently.
- **Early-month trend growth is a signup-ramp artifact**, not organic
  growth — explicitly called out above rather than hidden.
- **Single reference date for Recency**: static "as-of" date is a
  limitation of using a historical snapshot rather than a live, refreshing
  system.
