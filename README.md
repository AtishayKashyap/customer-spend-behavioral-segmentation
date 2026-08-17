# Customer Spend & Behavioral Segmentation Analytics

SQL analytics workflow (DuckDB) + Power BI report on anonymized transaction
data: monthly spend trends, category performance, channel & geographic
analysis, and RFM-based customer segmentation.

## What's actually in this repo (nothing here is fabricated)
- `data/generate_data.py` — reproducible synthetic dataset generator
  (fixed seed). Produces 51,085 transactions / 2,500 customers / 18 months,
  with intentionally documented data-quality issues.
- `sql/00_setup.sql` → `06_rfm_segmentation.sql` — the actual analytical SQL,
  run in order. Uses CTEs, `LAG()`, `RANK()`/`DENSE_RANK()`, `NTILE()`.
- `run_pipeline.py` — runs the whole SQL pipeline end-to-end in DuckDB and
  writes the `exports/*.csv` files.
- `exports/` — clean CSVs ready to drop into Power BI (see build guide).
- `docs/kpi_definitions_and_data_quality.md` — KPI definitions, real data
  quality check results, RFM logic, actual output numbers, business
  recommendations, and limitations.
- `docs/power_bi_build_guide.md` — step-by-step guide to actually build the
  Power BI report from the exports (Power BI itself can't run in this
  sandbox — you need to do this part on your own machine).
- `docs/interview_prep_qna.md` — anticipated interview questions with
  answers grounded only in what this project actually does.

## How to reproduce from scratch
```bash
pip install duckdb pandas numpy --break-system-packages
python3 data/generate_data.py     # regenerates data/*.csv
python3 run_pipeline.py           # runs all SQL, writes exports/*.csv
```

## What you still need to do yourself
1. **Actually build the Power BI report** using `docs/power_bi_build_guide.md`
   — this is non-negotiable for interview credibility. Screenshots or a
   .pbix file you can open live/show a recording of matters.
2. **Re-run the pipeline yourself** and look at the output — don't just
   read the docs. You should be able to reproduce every number verbally.
3. **Read `docs/interview_prep_qna.md` out loud to yourself once**, then
   again without looking, then explain it to a friend who knows nothing
   about SQL. If you can do that, you're ready.
