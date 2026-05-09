-- ============================================================
--  RetailDW  –  Complete Data Warehouse DDL
--  Author  : Portfolio Sample
--  Engine  : SQL Server (MSSQL)
--  Schema  : Star Schema – Retail / E-Commerce Domain
-- ============================================================

-- ─────────────────────────────────────────────────────────────
--  DATABASES
-- ─────────────────────────────────────────────────────────────
IF NOT EXISTS (SELECT name FROM sys.databases WHERE name = 'RetailDW')
    CREATE DATABASE RetailDW;
GO
USE RetailDW;
GO

-- ─────────────────────────────────────────────────────────────
--  SCHEMAS
-- ─────────────────────────────────────────────────────────────
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'stg')
    EXEC('CREATE SCHEMA stg');  -- raw / staging
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'dim')
    EXEC('CREATE SCHEMA dim');  -- dimensions
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'fact')
    EXEC('CREATE SCHEMA fact'); -- facts
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'rpt')
    EXEC('CREATE SCHEMA rpt');  -- reporting views
GO

-- ============================================================
--  STAGING LAYER  (mirrors raw source tables – no constraints)
-- ============================================================

-- Orders from e-commerce platform
DROP TABLE IF EXISTS stg.Orders;
CREATE TABLE stg.Orders (
    src_order_id        VARCHAR(50),
    customer_id         VARCHAR(50),
    order_date          VARCHAR(30),
    ship_date           VARCHAR(30),
    status              VARCHAR(30),
    channel             VARCHAR(30),
    region              VARCHAR(50),
    currency_code       VARCHAR(3),
    gross_amount        DECIMAL(18,4),
    discount_amount     DECIMAL(18,4),
    tax_amount          DECIMAL(18,4),
    net_amount          DECIMAL(18,4),
    etl_batch_id        INT,
    etl_load_ts         DATETIME2 DEFAULT SYSUTCDATETIME()
);

-- Order line items
DROP TABLE IF EXISTS stg.OrderItems;
CREATE TABLE stg.OrderItems (
    src_order_id        VARCHAR(50),
    line_number         INT,
    product_sku         VARCHAR(50),
    quantity            INT,
    unit_price          DECIMAL(18,4),
    line_discount       DECIMAL(18,4),
    line_total          DECIMAL(18,4),
    etl_batch_id        INT,
    etl_load_ts         DATETIME2 DEFAULT SYSUTCDATETIME()
);

-- Products from ERP/PIM
DROP TABLE IF EXISTS stg.Products;
CREATE TABLE stg.Products (
    product_sku         VARCHAR(50),
    product_name        VARCHAR(200),
    category_l1         VARCHAR(100),
    category_l2         VARCHAR(100),
    brand               VARCHAR(100),
    supplier_code       VARCHAR(50),
    cost_price          DECIMAL(18,4),
    list_price          DECIMAL(18,4),
    is_active           CHAR(1),
    etl_batch_id        INT,
    etl_load_ts         DATETIME2 DEFAULT SYSUTCDATETIME()
);

-- Customers from CRM
DROP TABLE IF EXISTS stg.Customers;
CREATE TABLE stg.Customers (
    customer_id         VARCHAR(50),
    first_name          VARCHAR(100),
    last_name           VARCHAR(100),
    email               VARCHAR(200),
    phone               VARCHAR(30),
    city                VARCHAR(100),
    country             VARCHAR(100),
    segment             VARCHAR(50),
    signup_date         VARCHAR(30),
    etl_batch_id        INT,
    etl_load_ts         DATETIME2 DEFAULT SYSUTCDATETIME()
);

-- ============================================================
--  DIMENSION LAYER
-- ============================================================

-- ──────────────  dim.Date  ───────────────────────────────────
DROP TABLE IF EXISTS dim.Date;
CREATE TABLE dim.Date (
    date_key            INT           NOT NULL PRIMARY KEY,   -- YYYYMMDD
    full_date           DATE          NOT NULL,
    day_of_week         TINYINT       NOT NULL,
    day_name            VARCHAR(10)   NOT NULL,
    day_of_month        TINYINT       NOT NULL,
    day_of_year         SMALLINT      NOT NULL,
    week_of_year        TINYINT       NOT NULL,
    month_number        TINYINT       NOT NULL,
    month_name          VARCHAR(10)   NOT NULL,
    month_short         CHAR(3)       NOT NULL,
    quarter_number      TINYINT       NOT NULL,
    quarter_name        CHAR(2)       NOT NULL,
    year_number         SMALLINT      NOT NULL,
    is_weekend          BIT           NOT NULL,
    is_holiday          BIT           NOT NULL DEFAULT 0,
    fiscal_year         SMALLINT      NOT NULL,   -- assumes Apr–Mar fiscal year
    fiscal_quarter      TINYINT       NOT NULL
);

-- ──────────────  dim.Customer  ───────────────────────────────
DROP TABLE IF EXISTS dim.Customer;
CREATE TABLE dim.Customer (
    customer_key        INT           IDENTITY(1,1) PRIMARY KEY,
    customer_id         VARCHAR(50)   NOT NULL,        -- business key
    full_name           VARCHAR(200)  NOT NULL,
    email               VARCHAR(200),
    city                VARCHAR(100),
    country             VARCHAR(100),
    segment             VARCHAR(50),
    signup_date_key     INT,
    -- SCD Type 2 columns
    row_effective_date  DATE          NOT NULL,
    row_expiry_date     DATE          NOT NULL DEFAULT '9999-12-31',
    is_current          BIT           NOT NULL DEFAULT 1,
    etl_load_ts         DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX ix_dim_customer_id ON dim.Customer (customer_id, is_current);

-- ──────────────  dim.Product  ────────────────────────────────
DROP TABLE IF EXISTS dim.Product;
CREATE TABLE dim.Product (
    product_key         INT           IDENTITY(1,1) PRIMARY KEY,
    product_sku         VARCHAR(50)   NOT NULL,        -- business key
    product_name        VARCHAR(200)  NOT NULL,
    category_l1         VARCHAR(100),
    category_l2         VARCHAR(100),
    brand               VARCHAR(100),
    supplier_code       VARCHAR(50),
    cost_price          DECIMAL(18,4),
    list_price          DECIMAL(18,4),
    is_active           BIT           NOT NULL DEFAULT 1,
    -- SCD Type 2
    row_effective_date  DATE          NOT NULL,
    row_expiry_date     DATE          NOT NULL DEFAULT '9999-12-31',
    is_current          BIT           NOT NULL DEFAULT 1,
    etl_load_ts         DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX ix_dim_product_sku ON dim.Product (product_sku, is_current);

-- ──────────────  dim.Channel  ────────────────────────────────
DROP TABLE IF EXISTS dim.Channel;
CREATE TABLE dim.Channel (
    channel_key         INT           IDENTITY(1,1) PRIMARY KEY,
    channel_code        VARCHAR(30)   NOT NULL UNIQUE,
    channel_name        VARCHAR(100)  NOT NULL,
    channel_group       VARCHAR(50)   NOT NULL  -- Online / In-Store / B2B
);

-- ──────────────  dim.Geography  ──────────────────────────────
DROP TABLE IF EXISTS dim.Geography;
CREATE TABLE dim.Geography (
    geography_key       INT           IDENTITY(1,1) PRIMARY KEY,
    region              VARCHAR(100),
    country             VARCHAR(100),
    country_iso2        CHAR(2),
    sub_region          VARCHAR(100)
);

-- ──────────────  dim.Currency  ───────────────────────────────
DROP TABLE IF EXISTS dim.Currency;
CREATE TABLE dim.Currency (
    currency_key        INT           IDENTITY(1,1) PRIMARY KEY,
    currency_code       CHAR(3)       NOT NULL UNIQUE,
    currency_name       VARCHAR(100)
);

-- ============================================================
--  FACT LAYER
-- ============================================================

-- ──────────────  fact.SalesOrder  (header grain)  ────────────
DROP TABLE IF EXISTS fact.SalesOrder;
CREATE TABLE fact.SalesOrder (
    sales_order_key     BIGINT        IDENTITY(1,1) PRIMARY KEY,
    -- Dimension keys
    order_date_key      INT           NOT NULL REFERENCES dim.Date(date_key),
    ship_date_key       INT               NULL REFERENCES dim.Date(date_key),
    customer_key        INT           NOT NULL REFERENCES dim.Customer(customer_key),
    channel_key         INT           NOT NULL REFERENCES dim.Channel(channel_key),
    geography_key       INT           NOT NULL REFERENCES dim.Geography(geography_key),
    currency_key        INT           NOT NULL REFERENCES dim.Currency(currency_key),
    -- Degenerate dimension
    order_number        VARCHAR(50)   NOT NULL,
    order_status        VARCHAR(30),
    -- Measures
    gross_amount        DECIMAL(18,4) NOT NULL,
    discount_amount     DECIMAL(18,4) NOT NULL DEFAULT 0,
    tax_amount          DECIMAL(18,4) NOT NULL DEFAULT 0,
    net_amount          DECIMAL(18,4) NOT NULL,
    line_count          SMALLINT      NOT NULL DEFAULT 1,
    -- Audit
    etl_batch_id        INT,
    etl_load_ts         DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX ix_fact_order_date   ON fact.SalesOrder (order_date_key);
CREATE INDEX ix_fact_customer     ON fact.SalesOrder (customer_key);
CREATE INDEX ix_fact_channel      ON fact.SalesOrder (channel_key);

-- ──────────────  fact.SalesOrderLine  (line grain)  ──────────
DROP TABLE IF EXISTS fact.SalesOrderLine;
CREATE TABLE fact.SalesOrderLine (
    sales_line_key      BIGINT        IDENTITY(1,1) PRIMARY KEY,
    -- Dimension keys
    order_date_key      INT           NOT NULL REFERENCES dim.Date(date_key),
    customer_key        INT           NOT NULL REFERENCES dim.Customer(customer_key),
    product_key         INT           NOT NULL REFERENCES dim.Product(product_key),
    channel_key         INT           NOT NULL REFERENCES dim.Channel(channel_key),
    geography_key       INT           NOT NULL REFERENCES dim.Geography(geography_key),
    currency_key        INT           NOT NULL REFERENCES dim.Currency(currency_key),
    -- Degenerate dimensions
    order_number        VARCHAR(50)   NOT NULL,
    line_number         SMALLINT      NOT NULL,
    -- Measures
    quantity            INT           NOT NULL,
    unit_price          DECIMAL(18,4) NOT NULL,
    cost_price          DECIMAL(18,4),
    line_discount       DECIMAL(18,4) NOT NULL DEFAULT 0,
    line_gross          DECIMAL(18,4) NOT NULL,
    line_net            DECIMAL(18,4) NOT NULL,
    gross_margin        AS (line_net - ISNULL(cost_price,0) * quantity) PERSISTED,
    -- Audit
    etl_batch_id        INT,
    etl_load_ts         DATETIME2     NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX ix_line_date         ON fact.SalesOrderLine (order_date_key);
CREATE INDEX ix_line_product      ON fact.SalesOrderLine (product_key);
CREATE INDEX ix_line_customer     ON fact.SalesOrderLine (customer_key);

-- ============================================================
--  REPORTING VIEWS
-- ============================================================

-- Monthly Sales Summary
CREATE OR ALTER VIEW rpt.v_MonthlySales AS
SELECT
    d.year_number                               AS [Year],
    d.month_number                              AS [Month Number],
    d.month_name                                AS [Month],
    d.quarter_name                              AS [Quarter],
    ch.channel_name                             AS [Channel],
    g.region                                    AS [Region],
    SUM(f.net_amount)                           AS [Net Revenue],
    SUM(f.gross_amount)                         AS [Gross Revenue],
    SUM(f.discount_amount)                      AS [Discounts],
    COUNT(DISTINCT f.order_number)              AS [Orders],
    SUM(f.line_count)                           AS [Line Items]
FROM  fact.SalesOrder f
JOIN  dim.Date        d  ON f.order_date_key = d.date_key
JOIN  dim.Channel     ch ON f.channel_key    = ch.channel_key
JOIN  dim.Geography   g  ON f.geography_key  = g.geography_key
GROUP BY d.year_number, d.month_number, d.month_name,
         d.quarter_name, ch.channel_name, g.region;
GO

-- Product Performance
CREATE OR ALTER VIEW rpt.v_ProductPerformance AS
SELECT
    p.category_l1                               AS [Category],
    p.category_l2                               AS [Sub-Category],
    p.brand                                     AS [Brand],
    p.product_name                              AS [Product],
    d.year_number                               AS [Year],
    d.quarter_name                              AS [Quarter],
    SUM(l.quantity)                             AS [Units Sold],
    SUM(l.line_net)                             AS [Net Revenue],
    SUM(l.gross_margin)                         AS [Gross Margin],
    CASE WHEN SUM(l.line_net) > 0
         THEN SUM(l.gross_margin) / SUM(l.line_net)
         ELSE 0 END                             AS [Margin %]
FROM  fact.SalesOrderLine l
JOIN  dim.Product         p  ON l.product_key    = p.product_key
JOIN  dim.Date            d  ON l.order_date_key = d.date_key
WHERE p.is_current = 1
GROUP BY p.category_l1, p.category_l2, p.brand, p.product_name,
         d.year_number, d.quarter_name;
GO

-- Customer 360
CREATE OR ALTER VIEW rpt.v_CustomerSummary AS
SELECT
    c.customer_id,
    c.full_name,
    c.segment,
    c.country,
    MIN(d_first.full_date)                      AS [First Order Date],
    MAX(d_last.full_date)                       AS [Last Order Date],
    COUNT(DISTINCT f.order_number)              AS [Total Orders],
    SUM(f.net_amount)                           AS [Lifetime Value],
    AVG(f.net_amount)                           AS [Avg Order Value],
    DATEDIFF(DAY, MAX(d_last.full_date),
             CAST(GETDATE() AS DATE))           AS [Days Since Last Order]
FROM  fact.SalesOrder f
JOIN  dim.Customer    c      ON f.customer_key    = c.customer_key AND c.is_current = 1
JOIN  dim.Date        d_first ON f.order_date_key = d_first.date_key
JOIN  dim.Date        d_last  ON f.order_date_key = d_last.date_key
GROUP BY c.customer_id, c.full_name, c.segment, c.country;
GO
