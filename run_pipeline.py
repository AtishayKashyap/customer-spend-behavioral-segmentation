import duckdb
import pathlib


PROJECT_ROOT = pathlib.Path(__file__).resolve().parent

con = duckdb.connect()
sql_dir = PROJECT_ROOT / "sql"
export_dir = PROJECT_ROOT / "exports"
export_dir.mkdir(exist_ok=True)

def run_statements(text):
    """Split SQL text on ';' and execute each statement in order."""
    stmts = [s.strip() for s in text.split(";") if s.strip()]
    last_df = None
    for stmt in stmts:
        result = con.execute(stmt)
        try:
            last_df = result.fetchdf()
        except Exception:
            last_df = None
    return last_df

print("="*80, "\n00_setup.sql\n", "="*80)
data_dir = (PROJECT_ROOT / "data").as_posix()
setup_sql = (sql_dir / "00_setup.sql").read_text().replace("{{DATA_DIR}}", data_dir)
run_statements(setup_sql)

print("="*80, "\n01_data_quality_checks.sql\n", "="*80)
dq_text = (sql_dir / "01_data_quality_checks.sql").read_text()
# run each SELECT block separately and print
blocks = [b.strip() for b in dq_text.split(";") if b.strip() and not b.strip().startswith("--")]
for i, block in enumerate(blocks):
    try:
        df = con.execute(block).fetchdf()
        print(f"\n--- DQ check block {i+1} ---")
        print(df.to_string(index=False))
    except Exception as e:
        print(f"block {i+1} skipped/comment-only: {e}")

print("\n", "="*80, "\n02_clean_transactions_view.sql\n", "="*80)
run_statements((sql_dir / "02_clean_transactions_view.sql").read_text())
print(con.execute("SELECT COUNT(*) AS clean_row_count FROM transactions_clean").fetchdf())

print("\n", "="*80, "\n03_monthly_spend_trends.sql\n", "="*80)
df3 = run_statements((sql_dir / "03_monthly_spend_trends.sql").read_text())
print(df3.to_string(index=False))
df3.to_csv(export_dir / "monthly_spend_trends.csv", index=False)

print("\n", "="*80, "\n04_category_performance_ranking.sql\n", "="*80)
text4 = (sql_dir / "04_category_performance_ranking.sql").read_text()
parts4 = [p.strip() for p in text4.split(";\n\n-- Overall")]
q1 = parts4[0]
q2 = "-- Overall" + parts4[1] if len(parts4) > 1 else None
df4a = con.execute(q1).fetchdf()
print("\n-- category monthly ranking (sample) --")
print(df4a.head(15).to_string(index=False))
df4a.to_csv(export_dir / "category_monthly_ranking.csv", index=False)
if q2:
    df4b = con.execute(q2).fetchdf()
    print("\n-- overall category leaderboard --")
    print(df4b.to_string(index=False))
    df4b.to_csv(export_dir / "category_overall_leaderboard.csv", index=False)

print("\n", "="*80, "\n05_channel_and_geo_trends.sql\n", "="*80)
text5 = (sql_dir / "05_channel_and_geo_trends.sql").read_text()
blocks5 = [b.strip() for b in text5.split(";") if b.strip() and not b.strip().startswith("--")]
names5 = ["channel_performance", "geo_state_trends", "geo_city_top10"]
for name, block in zip(names5, blocks5):
    df = con.execute(block).fetchdf()
    print(f"\n-- {name} --")
    print(df.to_string(index=False))
    df.to_csv(export_dir / f"{name}.csv", index=False)

print("\n", "="*80, "\n06_rfm_segmentation.sql\n", "="*80)
text6 = (sql_dir / "06_rfm_segmentation.sql").read_text()
# first statement creates the view, second is customer-level select (not run), third is summary
# We'll just execute the view creation then run two selects explicitly.
create_view_stmt = text6.split("-- Segment summary")[0]
con.execute(create_view_stmt)
df6_customers = con.execute("SELECT * FROM customer_rfm ORDER BY monetary DESC").fetchdf()
print("\n-- customer_rfm sample (top 10 by monetary) --")
print(df6_customers.head(10).to_string(index=False))
df6_customers.to_csv(export_dir / "customer_rfm.csv", index=False)

summary_stmt = """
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
ORDER BY segment_total_spend DESC
"""
df6_summary = con.execute(summary_stmt).fetchdf()
print("\n-- RFM segment summary --")
print(df6_summary.to_string(index=False))
df6_summary.to_csv(export_dir / "rfm_segment_summary.csv", index=False)


clean_txn_path = (export_dir / "transactions_clean.csv").as_posix()
customers_path = (export_dir / "customers.csv").as_posix()
con.execute(f"COPY transactions_clean TO '{clean_txn_path}' (HEADER, DELIMITER ',')")
con.execute(f"COPY raw_customers TO '{customers_path}' (HEADER, DELIMITER ',')")

print(f"\nDone. Exports written to {export_dir}")
