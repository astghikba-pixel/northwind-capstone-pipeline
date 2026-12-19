# Northwind Capstone: End-to-End Enterprise Analytics Pipeline

An automated, idempotent analytics pipeline built on the classic **Northwind Traders** OLTP dataset:

**11 raw CSV files → Python → MySQL `stg` (1:1 staging) → SQL upserts → MySQL `dw` (star schema) → statistical analysis (Python) + executive Power BI dashboard.**

---

## 1. Architecture

```
 data/raw/*.csv (11 files)
        │  src/stage_raw_data.py   (extract + TRUNCATE/INSERT, 1:1)
        ▼
 ┌──────────── MySQL ────────────┐
 │  stg schema (raw, 11 tables)  │
 │        │ sql/04, sql/05        │   INSERT ... SELECT ... ON DUPLICATE KEY UPDATE
 │        ▼                       │
 │  dw schema (star schema)       │ ◄── sql/03: dim_date generator 1990-01-01 … 9999-12-31
 └────────┬──────────────┬────────┘
          ▼              ▼
 notebooks/statistical_   reports/northwind_executive_
 analysis.ipynb           dashboard.pbix (Import mode)
```

| Phase | What happens | Code |
|---|---|---|
| 1. Ingestion | Extract 11 CSV files to `data/raw/`, load them **1:1** into `stg` (same column names, original types). Truncate-and-reload makes every run repeatable. | `src/stage_raw_data.py`, `sql/02_create_staging.sql` |
| 2. Modeling | Build the star schema in `dw` with **idempotent UPSERTs**, then validate (row counts, duplicates, orphans, totals). | `src/transform_warehouse.py`, `sql/03–05` |
| 3. Consumption | Hypothesis testing in Python and an interactive Power BI report on top of `dw`. | `notebooks/`, `reports/` |

### Schema isolation
In MySQL a *schema* is the same object as a *database*. The analytical database therefore has two physically
isolated schemas: `stg` (raw landing zone) and `dw` (production star schema).

---

## 2. Star schema (`dw`)

```
                      dim_date  (order date: active, shipped date: role-playing)
                          │
 dim_customer ─────── fact_sales ─────── dim_product   (product + category + supplier)
                      │         │
              dim_employee    dim_shipper   (employee + manager + territory region)
```

| Table | Grain / content | Keys |
|---|---|---|
| `fact_sales` | one row per **order line** (order_id + product_id): quantity, unit price, discount, gross/discount/net amount, allocated freight, days to ship, late flag | `sales_key` PK, UNIQUE (`order_id`,`product_id`), 7 FKs |
| `dim_customer` | customers + derived continent | `customer_key` PK, `customer_id` UNIQUE |
| `dim_product` | products flattened with **categories** and **suppliers**, price band, status | `product_key` PK, `product_id` UNIQUE |
| `dim_employee` | employees flattened with **manager**, **territories → region** | `employee_key` PK, `employee_id` UNIQUE |
| `dim_shipper` | shipping companies | `shipper_key` PK, `shipper_id` UNIQUE |
| `dim_date` | **2,925,592 days** from 1990-01-01 to 9999-12-31: year, semester, quarter, month (num/name/short), year-month, ISO week, day of week/name, weekend flags, month/quarter boundaries, fiscal year/quarter/month (fiscal year starts 1 July) | `date_key` (YYYYMMDD) PK |

Derived measures in the fact table: `gross_amount = unit_price × quantity`, `discount_amount = gross × discount`,
`net_amount = gross − discount`, `freight_allocated` = order freight split by each line's share of order value.

### How idempotency is guaranteed
* Every dimension has a **UNIQUE natural key**. `INSERT … SELECT … ON DUPLICATE KEY UPDATE` inserts new members and
  only updates attributes of existing ones, so **surrogate keys never change**.
* The fact table has a UNIQUE line key (`order_id`, `product_id`) and is upserted the same way. Lines that disappear from the
  source are deleted, so `dw` always mirrors `stg`.
* Foreign keys from `fact_sales` to all dimensions make orphan rows impossible.
* `dim_date` is filled by the stored procedure `dw.sp_build_dim_date`, which inserts only missing dates.
* `python run_pipeline.py --runs 2` runs the pipeline twice and compares `CHECKSUM TABLE` of every `dw` table.
  Result: **identical state** (tested on the real data).

---

## 3. Repository structure

```
northwind-capstone-pipeline/
├── .gitignore
├── .env.example                 # copy to .env with your MySQL credentials
├── README.md
├── requirements.txt
├── run_pipeline.py              # master entry point
├── data/raw/                    # 11 raw CSV files (raw_orders.csv, raw_order_details.csv, ...)
├── sql/
│   ├── 01_create_db_and_schemas.sql
│   ├── 02_create_staging.sql
│   ├── 03_create_warehouse.sql  # star schema DDL + dim_date generator
│   ├── 04_upsert_dimensions.sql
│   └── 05_upsert_fact_sales.sql
├── src/
│   ├── __init__.py
│   ├── config.py
│   ├── db_connector.py
│   ├── stage_raw_data.py
│   └── transform_warehouse.py
├── notebooks/
│   └── statistical_analysis.ipynb
└── reports/
    ├── northwind_executive_dashboard.pbix
    ├── northwind_executive_dashboard.pbip (+ .SemanticModel / .Report folders)
    ├── custom_theme_northwind_dashboard.json
    ├── POWERBI_BUILD_GUIDE.md
    └── dax/01_udfs_and_measures.dax
```

---

## 4. Setup & run

**Requirements:** Python 3.10+, MySQL 8.x (MariaDB 10.6+ also works), Power BI Desktop with MySQL Connector/NET.

```bash
git clone https://github.com/<your-user>/northwind-capstone-pipeline.git
cd northwind-capstone-pipeline
python -m venv .venv
# Windows: .venv\Scripts\activate      macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt

cp .env.example .env          # Windows: copy .env.example .env
# edit .env: DB_USER / DB_PASSWORD of a MySQL user that can create schemas

python run_pipeline.py                 # build everything (first run ~30-60 s: date dimension)
python run_pipeline.py --runs 2        # prove idempotency (checksums identical)
python run_pipeline.py --refresh-raw   # re-download raw CSVs from the source repository
```

Expected output (end of a run):

```
[OK ] stg order lines vs fact rows (must be equal)  0
[OK ] duplicate fact lines (must be 0)              0
[OK ] fact rows without customer (must be 0)        0
...
dw.dim_customer      91 rows      dw.dim_product     77 rows
dw.dim_employee       9 rows      dw.dim_shipper      3 rows
dw.dim_date     2925592 rows      dw.fact_sales     2155 rows
Idempotency check: dw state identical across 2 runs -> True
```

Then open the notebook: `jupyter notebook notebooks/statistical_analysis.ipynb` → *Run All*.

---

## 5. Statistical insights (α = 0.05)

| # | Business question → hypothesis | Test | Result |
|---|---|---|---|
| H1 | Do discounts increase units per order line? | Welch t-test, Mann-Whitney U | **Yes.** 27.1 vs 21.7 units (+5.4, 95% CI 3.7–7.1), p < 0.001, Cohen's d = 0.28 |
| H2 | Does the discount **level** matter? | ANOVA, Kruskal-Wallis, Tukey HSD | Discounts vs no discount differ (p < 0.001), but **no discount level differs from another**: 5% works as well as 25% |
| H3 | Does order value differ by continent? | Kruskal-Wallis, ANOVA on log values | **Not significant** (p = 0.050 and 0.064). North America is highest on average (1,774 vs 1,533 Europe, 1,185 South America) |
| H4 | Is late delivery related to the shipper? | Chi-square test of independence | **No** (χ² = 0.77, p = 0.68). Late rates 3.6% – 5.1% |
| H5 | What drives freight cost? | Spearman correlation, OLS regression | Order value: ρ = 0.78, elasticity 0.94 (p < 0.001). Shipper: **not significant**. R² = 0.58 |

Key figures: net sales **1,265,793**, discounts given **88,666**, 830 orders, average order value **1,525**,
late-shipment rate **4.6%**.

## 6. Business recommendations

1. **Cap standard discounts at 5%.** Discounts lift volume, but larger discounts add no extra volume (H1, H2);
   the Power BI *Discount Cap* what-if parameter shows the revenue impact of the cap.
2. **Grow the number of orders, not the order size, by region.** Typical order value is similar across continents (H3).
3. **Fix late deliveries inside the order process.** The carrier does not explain lateness (H4).
4. **Pick carriers by contract price.** Freight scales almost 1:1 with order value and does not depend on the shipper (H5);
   consider a free-shipping threshold for large orders.

*Limitations:* observational data (association, not causation), ~22 months of history.

---

## 7. Power BI dashboard

Connected to `dw` in Import mode with 1-to-many single-direction relationships (shipped date as an inactive
role-playing relationship). Pages: **Executive Summary**, **Sales & Discounts**, **Operations & Shipping**,
**Customer Detail** (drillthrough) and a hidden **product tooltip** page.

Features: explicit DAX measures (time intelligence, rolling averages, YoY), calculated tables (`t_TopCustomers`,
`t_ShipperScorecard`), calculated columns, field parameters (*Breakdown By*, *Metric*), a what-if parameter
(*Discount Cap*), dynamic titles, outlier highlighting (z-score UDF), annotations, an **M UDF**
(`fnDeliveryStatus`), **DAX UDFs** (`fn_PctChange`, `fn_IsOutlier`, `fn_DiscountBand`, `fn_SemesterToDate`)
and a custom JSON theme. Build steps: `reports/POWERBI_BUILD_GUIDE.md`.

## 8. Data source
Northwind CSV dump: <https://github.com/tmcnab/northwind-mongo> (11 normalized tables).
