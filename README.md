# RetailDW — Data Warehouse & Power BI Sample Project

**Stack:** SQL Server (MSSQL) · Star Schema · ETL Stored Procedures · Power BI-ready views

---

## What's Included

| File | Purpose |
|---|---|
| `sql/00_create_warehouse.sql` | Full DDL: schemas, staging, dimensions, facts, reporting views |
| `sql/01_etl_procedures.sql` | ETL stored procedures (SCD Type 2, batch orchestrator) |
| `sql/02_seed_data.sql` | Sample data + full ETL run to verify everything works |
| `dashboard/RetailDW_Dashboard.html` | Interactive Power BI-style dashboard (open in any browser) |

---

## Architecture

```
Source Systems            Staging (stg)          Warehouse (dim/fact)       Reporting (rpt)
─────────────────         ──────────────          ────────────────────       ──────────────
E-Commerce DB   ───ETL──► stg.Orders          ──► dim.Date               ──► v_MonthlySales
ERP / PIM       ───ETL──► stg.Products        ──► dim.Customer (SCD2)    ──► v_ProductPerf.
CRM             ───ETL──► stg.Customers       ──► dim.Product (SCD2)     ──► v_CustomerSum.
                          stg.OrderItems      ──► dim.Channel
                                              ──► dim.Geography
                                              ──► fact.SalesOrder
                                              ──► fact.SalesOrderLine
                                                      │
                                                      └──────────────────────► Power BI
```

### Design Decisions

1. **Star Schema** over snowflake: simpler DAX measures, faster Power BI queries, easier maintenance.
2. **SCD Type 2** on Customer & Product: full historical accuracy — price changes, segment moves are all tracked.
3. **Surrogate keys** on all dimensions: decouples the warehouse from source system IDs, handles null/unknown members cleanly.
4. **Separate Staging schema**: raw data lands here first, allowing reruns, debugging, and auditability without touching the warehouse.
5. **Batch ID on every row**: every ETL run is traceable; supports idempotent reloads.
6. **Computed column `gross_margin`** on `fact.SalesOrderLine` (PERSISTED): zero query-time cost for the most common calculation.
7. **Reporting views** (`rpt.*`): Power BI connects here, not to raw fact/dim tables — this isolates report consumers from future schema changes.

---

## Power BI Connection Setup

```
Server:   <your-mssql-server>
Database: RetailDW
Schema:   rpt   ← connect to reporting views only
```

**Recommended measures (DAX):**
```dax
Net Revenue    = SUM(v_MonthlySales[Net Revenue])
MoM Growth %   = DIVIDE([Net Revenue] - CALCULATE([Net Revenue], DATEADD('dim Date'[full_date], -1, MONTH)), CALCULATE([Net Revenue], DATEADD('dim Date'[full_date], -1, MONTH)))
Gross Margin % = DIVIDE(SUM(v_ProductPerformance[Gross Margin]), SUM(v_ProductPerformance[Net Revenue]))
```

---

## Running the Project

```sql
-- 1. Create the database and all objects
:r sql/00_create_warehouse.sql

-- 2. Create ETL procedures
:r sql/01_etl_procedures.sql

-- 3. Load seed data and verify
:r sql/02_seed_data.sql

-- 4. Verify data
SELECT * FROM rpt.v_MonthlySales;
SELECT * FROM rpt.v_ProductPerformance;
SELECT * FROM rpt.v_CustomerSummary;
```

---

## ETL Orchestration (Nightly)

The master procedure `etl.usp_RunDailyLoad` runs the full load in the correct order:

```sql
-- SQL Agent Job or SSIS package calls:
EXEC etl.usp_RunDailyLoad;  -- uses today's date as batch ID
```

For incremental loads, populate `stg.*` tables with the day's delta, then call the procedure with the batch ID matching the records you inserted.

---

## Extending the Warehouse

| Need | What to do |
|---|---|
| New source system | Add `stg.NewSource` table, add load step to `etl.usp_RunDailyLoad` |
| New KPI | Add computed column or view in `rpt` schema; update Power BI dataset |
| Track product price history | Already handled — `dim.Product` is SCD Type 2 |
| Multi-currency reporting | Join `fact.*` to `dim.Currency`; add an FX rate table + bridge |
| New channel type | Insert a row into `dim.Channel` — no schema change needed |
