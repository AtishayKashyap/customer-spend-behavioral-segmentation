"""
generate_data.py
-----------------
Generates a synthetic, anonymized retail/e-commerce transaction dataset
for the "Customer Spend & Behavioral Segmentation Analytics" project.

"""

import numpy as np
import pandas as pd
import pathlib


DATA_DIR = pathlib.Path(__file__).resolve().parent

rng = np.random.default_rng(42)  # fixed seed -> fully reproducible

N_CUSTOMERS = 2500
START_DATE = pd.Timestamp("2024-01-01")
END_DATE = pd.Timestamp("2025-06-30")

CATEGORIES = ["Grocery", "Electronics", "Apparel", "Home & Kitchen",
              "Beauty & Personal Care", "Sports & Outdoors", "Books & Media"]
CATEGORY_WEIGHTS = [0.28, 0.16, 0.18, 0.14, 0.12, 0.07, 0.05]

CHANNELS = ["Online App", "Website", "In-Store", "Marketplace"]
CHANNEL_WEIGHTS = [0.34, 0.27, 0.24, 0.15]

CITIES = ["Mumbai", "Delhi", "Bengaluru", "Pune", "Chennai", "Hyderabad",
          "Kolkata", "Ahmedabad", "Jaipur", "Chandigarh"]
CITY_WEIGHTS = [0.16, 0.15, 0.14, 0.10, 0.09, 0.09, 0.08, 0.07, 0.06, 0.06]

STATE_MAP = {
    "Mumbai": "Maharashtra", "Pune": "Maharashtra",
    "Delhi": "Delhi", "Chandigarh": "Chandigarh",
    "Bengaluru": "Karnataka", "Chennai": "Tamil Nadu",
    "Hyderabad": "Telangana", "Kolkata": "West Bengal",
    "Ahmedabad": "Gujarat", "Jaipur": "Rajasthan",
}

AVG_PRICE_BY_CATEGORY = {
    "Grocery": 650, "Electronics": 4200, "Apparel": 1400,
    "Home & Kitchen": 2100, "Beauty & Personal Care": 800,
    "Sports & Outdoors": 1700, "Books & Media": 500,
}

# ---- 1. Customers: heterogeneous "customer types" so RFM has real structure ----
# Each customer gets a latent activity profile that drives how many
# transactions they make and how recently -> creates genuine segments,
# rather than hand-picking segment outputs.
customer_ids = [f"CUST{str(i).zfill(5)}" for i in range(1, N_CUSTOMERS + 1)]

# latent type shares: 12% high-value/loyal, 23% frequent-moderate,
# 30% category-concentrated casual, 25% low-activity, 10% one-time/lapsed
type_probs = [0.12, 0.23, 0.30, 0.25, 0.10]
types = rng.choice(
    ["loyal_high_value", "frequent_moderate", "casual_concentrated",
     "low_activity", "one_time_lapsed"],
    size=N_CUSTOMERS, p=type_probs
)

home_city = rng.choice(CITIES, size=N_CUSTOMERS, p=CITY_WEIGHTS)
signup_date = START_DATE + pd.to_timedelta(
    rng.integers(0, 200, size=N_CUSTOMERS), unit="D"
)

customers = pd.DataFrame({
    "customer_id": customer_ids,
    "customer_type_latent": types,   # kept only for validation, NOT used in SQL
    "home_city": home_city,
    "signup_date": signup_date,
})

# ---- 2. Transactions ----
rows = []
txn_counter = 1

TYPE_PARAMS = {
    # (avg monthly txns, category concentration (0-1, higher = buys mostly 1 category),
    #  recency bias: fraction of activity pushed into last 3 months)
    "loyal_high_value":     dict(monthly_txn=3.2, concentration=0.25, recent_bias=0.30, price_mult=1.6),
    "frequent_moderate":    dict(monthly_txn=1.8, concentration=0.30, recent_bias=0.20, price_mult=1.0),
    "casual_concentrated":  dict(monthly_txn=1.1, concentration=0.70, recent_bias=0.15, price_mult=0.85),
    "low_activity":         dict(monthly_txn=0.4, concentration=0.40, recent_bias=0.05, price_mult=0.8),
    "one_time_lapsed":      dict(monthly_txn=0.08, concentration=1.00, recent_bias=0.0, price_mult=0.9),
}

months = pd.date_range(START_DATE, END_DATE, freq="MS")
n_months = len(months)

for _, cust in customers.iterrows():
    params = TYPE_PARAMS[cust["customer_type_latent"]]
    # pick this customer's preferred category (for concentrated buyers)
    fav_category = rng.choice(CATEGORIES, p=CATEGORY_WEIGHTS)

    for m_idx, month_start in enumerate(months):
        if month_start < cust["signup_date"].replace(day=1):
            continue
        # recency bias: more likely to transact in last 3 months
        recency_boost = 1.0
        if m_idx >= n_months - 3:
            recency_boost = 1.0 + params["recent_bias"] * 2

        expected_txns = params["monthly_txn"] * recency_boost
        n_txns = rng.poisson(lam=max(expected_txns, 0.01))

        for _ in range(n_txns):
            day = rng.integers(1, 29)
            txn_date = month_start + pd.Timedelta(days=int(day) - 1)
            if txn_date > END_DATE:
                continue

            use_fav = rng.random() < params["concentration"]
            category = fav_category if use_fav else rng.choice(CATEGORIES, p=CATEGORY_WEIGHTS)

            base_price = AVG_PRICE_BY_CATEGORY[category]
            amount = round(
                max(50, rng.lognormal(mean=np.log(base_price * params["price_mult"]), sigma=0.5)), 2
            )

            channel = rng.choice(CHANNELS, p=CHANNEL_WEIGHTS)
            city = cust["home_city"] if rng.random() < 0.9 else rng.choice(CITIES, p=CITY_WEIGHTS)

            # ~0.8% of transactions are refunds/returns (negative amount)
            is_refund = rng.random() < 0.008
            if is_refund:
                amount = -abs(amount) * rng.uniform(0.3, 1.0)

            rows.append({
                "transaction_id": f"TXN{str(txn_counter).zfill(7)}",
                "customer_id": cust["customer_id"],
                "transaction_date": txn_date.strftime("%Y-%m-%d"),
                "category": category,
                "channel": channel,
                "city": city,
                "amount": round(amount, 2),
            })
            txn_counter += 1

txns = pd.DataFrame(rows)

# ---- 3. Inject documented data-quality issues ----
# (a) ~1.5% missing city
mask_missing_city = rng.random(len(txns)) < 0.015
txns.loc[mask_missing_city, "city"] = None

# (b) ~0.4% exact duplicate rows (simulate double-posting)
dup_frac = 0.004
n_dupes = int(len(txns) * dup_frac)
dupe_rows = txns.sample(n=n_dupes, random_state=1).copy()
txns = pd.concat([txns, dupe_rows], ignore_index=True)

# (c) state mapping derived from city (nullable where city is null)
txns["state"] = txns["city"].map(STATE_MAP)

# shuffle and reset transaction_id ordering isn't critical; keep as-is but shuffle rows
txns = txns.sample(frac=1.0, random_state=7).reset_index(drop=True)

# ---- 4. Save ----
customers_out = customers.drop(columns=["customer_type_latent"])  # not exposed to SQL layer
customers_out.to_csv(DATA_DIR / "customers.csv", index=False)
txns.to_csv(DATA_DIR / "transactions.csv", index=False)

print("customers:", customers_out.shape)
print("transactions:", txns.shape)
print(txns.head())
print("\nNulls in city:", txns["city"].isna().sum())
print("Refund rows (amount<0):", (txns["amount"] < 0).sum())
print("Exact duplicate rows:", txns.duplicated().sum())
