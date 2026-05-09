-- ============================================================
--  RetailDW  –  ETL Stored Procedures
--  Handles: Date dim population, SCD Type 2, Fact loads
-- ============================================================
USE RetailDW;
GO

-- ─────────────────────────────────────────────────────────────
--  UTILITY: Populate dim.Date (run once, covers 10 years)
-- ─────────────────────────────────────────────────────────────
CREATE OR ALTER PROCEDURE dim.usp_LoadDateDimension
    @StartDate DATE = '2020-01-01',
    @EndDate   DATE = '2030-12-31'
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @d DATE = @StartDate;

    WHILE @d <= @EndDate
    BEGIN
        DECLARE @key    INT  = YEAR(@d)*10000 + MONTH(@d)*100 + DAY(@d);
        DECLARE @month  TINYINT = MONTH(@d);
        DECLARE @fyear  SMALLINT = CASE WHEN @month >= 4 THEN YEAR(@d) ELSE YEAR(@d)-1 END;
        DECLARE @fq     TINYINT  = (((@month + 8) % 12) / 3) + 1;

        IF NOT EXISTS (SELECT 1 FROM dim.Date WHERE date_key = @key)
        INSERT INTO dim.Date VALUES (
            @key, @d,
            DATEPART(WEEKDAY,@d), DATENAME(WEEKDAY,@d),
            DAY(@d), DATEPART(DAYOFYEAR,@d),
            DATEPART(WEEK,@d),
            @month, DATENAME(MONTH,@d), LEFT(DATENAME(MONTH,@d),3),
            DATEPART(QUARTER,@d), 'Q'+CAST(DATEPART(QUARTER,@d) AS CHAR(1)),
            YEAR(@d),
            CASE WHEN DATEPART(WEEKDAY,@d) IN (1,7) THEN 1 ELSE 0 END,
            0,   -- is_holiday – update with public-holiday table
            @fyear, @fq
        );
        SET @d = DATEADD(DAY,1,@d);
    END;

    PRINT 'dim.Date loaded from '+CAST(@StartDate AS VARCHAR)+' to '+CAST(@EndDate AS VARCHAR);
END;
GO

-- ─────────────────────────────────────────────────────────────
--  ETL: Load dim.Customer  (SCD Type 2)
-- ─────────────────────────────────────────────────────────────
CREATE OR ALTER PROCEDURE dim.usp_LoadCustomer
    @BatchID INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        -- Expire rows where tracked attributes have changed
        UPDATE c
        SET    c.row_expiry_date = CAST(GETDATE() AS DATE),
               c.is_current      = 0
        FROM   dim.Customer c
        JOIN   stg.Customers s ON s.customer_id = c.customer_id
        WHERE  c.is_current = 1
          AND  c.etl_batch_id  != @BatchID  -- avoid re-processing same batch
          AND (
               ISNULL(c.full_name,'') != ISNULL(LTRIM(RTRIM(s.first_name+' '+s.last_name)),'')
            OR ISNULL(c.segment,'')   != ISNULL(s.segment,'')
            OR ISNULL(c.country,'')   != ISNULL(s.country,'')
          );

        -- Insert new / changed rows
        INSERT INTO dim.Customer
            (customer_id, full_name, email, city, country, segment,
             signup_date_key, row_effective_date, is_current, etl_load_ts)
        SELECT
            s.customer_id,
            LTRIM(RTRIM(s.first_name+' '+s.last_name)),
            s.email,
            s.city,
            s.country,
            s.segment,
            TRY_CAST(REPLACE(s.signup_date,'-','') AS INT),
            CAST(GETDATE() AS DATE),
            1,
            SYSUTCDATETIME()
        FROM  stg.Customers s
        WHERE s.etl_batch_id = @BatchID
          AND NOT EXISTS (
                SELECT 1 FROM dim.Customer c
                WHERE  c.customer_id = s.customer_id
                  AND  c.is_current  = 1
                  AND  ISNULL(c.full_name,'') = ISNULL(LTRIM(RTRIM(s.first_name+' '+s.last_name)),'')
                  AND  ISNULL(c.segment,'')   = ISNULL(s.segment,'')
                  AND  ISNULL(c.country,'')   = ISNULL(s.country,'')
              );

        COMMIT TRANSACTION;
        PRINT 'dim.Customer load complete – batch '+CAST(@BatchID AS VARCHAR);
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- ─────────────────────────────────────────────────────────────
--  ETL: Load dim.Product  (SCD Type 2)
-- ─────────────────────────────────────────────────────────────
CREATE OR ALTER PROCEDURE dim.usp_LoadProduct
    @BatchID INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        -- Expire changed rows
        UPDATE p
        SET    p.row_expiry_date = CAST(GETDATE() AS DATE),
               p.is_current      = 0
        FROM   dim.Product p
        JOIN   stg.Products s ON s.product_sku = p.product_sku
        WHERE  p.is_current = 1
          AND (
               ISNULL(p.product_name,'') != ISNULL(s.product_name,'')
            OR ISNULL(p.category_l1,'')  != ISNULL(s.category_l1,'')
            OR ISNULL(p.cost_price,0)    != ISNULL(s.cost_price,0)
            OR ISNULL(p.list_price,0)    != ISNULL(s.list_price,0)
          );

        -- Insert new / changed
        INSERT INTO dim.Product
            (product_sku, product_name, category_l1, category_l2,
             brand, supplier_code, cost_price, list_price, is_active,
             row_effective_date, is_current, etl_load_ts)
        SELECT
            s.product_sku, s.product_name, s.category_l1, s.category_l2,
            s.brand, s.supplier_code, s.cost_price, s.list_price,
            CASE WHEN s.is_active = 'Y' THEN 1 ELSE 0 END,
            CAST(GETDATE() AS DATE), 1, SYSUTCDATETIME()
        FROM  stg.Products s
        WHERE s.etl_batch_id = @BatchID
          AND NOT EXISTS (
                SELECT 1 FROM dim.Product p
                WHERE  p.product_sku = s.product_sku AND p.is_current = 1
                  AND  ISNULL(p.product_name,'') = ISNULL(s.product_name,'')
                  AND  ISNULL(p.cost_price,0)    = ISNULL(s.cost_price,0)
              );

        COMMIT TRANSACTION;
        PRINT 'dim.Product load complete – batch '+CAST(@BatchID AS VARCHAR);
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- ─────────────────────────────────────────────────────────────
--  ETL: Load fact.SalesOrder + fact.SalesOrderLine
-- ─────────────────────────────────────────────────────────────
CREATE OR ALTER PROCEDURE fact.usp_LoadSalesOrders
    @BatchID INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;
    BEGIN TRY

        -- ── Upsert dim.Channel (Type 1 – simple)
        MERGE dim.Channel AS tgt
        USING (
            SELECT DISTINCT channel AS channel_code,
                   UPPER(LEFT(channel,1))+LOWER(SUBSTRING(channel,2,100)) AS channel_name,
                   CASE
                       WHEN channel IN ('WEB','APP','ONLINE') THEN 'Online'
                       WHEN channel IN ('B2B','WHOLESALE')    THEN 'B2B'
                       ELSE 'In-Store'
                   END AS channel_group
            FROM   stg.Orders WHERE etl_batch_id = @BatchID
        ) AS src ON src.channel_code = tgt.channel_code
        WHEN NOT MATCHED THEN
            INSERT (channel_code, channel_name, channel_group)
            VALUES (src.channel_code, src.channel_name, src.channel_group);

        -- ── Upsert dim.Geography
        MERGE dim.Geography AS tgt
        USING (SELECT DISTINCT region, country FROM stg.Orders WHERE etl_batch_id = @BatchID) AS src
            ON src.region = tgt.region AND src.country = tgt.country
        WHEN NOT MATCHED THEN
            INSERT (region, country) VALUES (src.region, src.country);

        -- ── Upsert dim.Currency
        MERGE dim.Currency AS tgt
        USING (SELECT DISTINCT currency_code FROM stg.Orders WHERE etl_batch_id = @BatchID) AS src
            ON src.currency_code = tgt.currency_code
        WHEN NOT MATCHED THEN INSERT (currency_code) VALUES (src.currency_code);

        -- ── Fact SalesOrder
        INSERT INTO fact.SalesOrder
            (order_date_key, ship_date_key, customer_key, channel_key,
             geography_key, currency_key, order_number, order_status,
             gross_amount, discount_amount, tax_amount, net_amount,
             line_count, etl_batch_id)
        SELECT
            TRY_CAST(REPLACE(CONVERT(VARCHAR,TRY_CAST(o.order_date AS DATE),112),'','') AS INT),
            TRY_CAST(REPLACE(CONVERT(VARCHAR,TRY_CAST(o.ship_date  AS DATE),112),'','') AS INT),
            c.customer_key,
            ch.channel_key,
            g.geography_key,
            cu.currency_key,
            o.src_order_id,
            o.status,
            o.gross_amount, o.discount_amount, o.tax_amount, o.net_amount,
            COUNT(li.line_number) OVER (PARTITION BY o.src_order_id),
            @BatchID
        FROM       stg.Orders    o
        JOIN       dim.Customer  c  ON c.customer_id  = o.customer_id  AND c.is_current = 1
        JOIN       dim.Channel   ch ON ch.channel_code = o.channel
        JOIN       dim.Geography g  ON g.region = o.region AND g.country = o.country
        JOIN       dim.Currency  cu ON cu.currency_code = o.currency_code
        LEFT JOIN  stg.OrderItems li ON li.src_order_id = o.src_order_id AND li.etl_batch_id = @BatchID
        WHERE      o.etl_batch_id = @BatchID
          AND NOT EXISTS (SELECT 1 FROM fact.SalesOrder f WHERE f.order_number = o.src_order_id);

        -- ── Fact SalesOrderLine
        INSERT INTO fact.SalesOrderLine
            (order_date_key, customer_key, product_key, channel_key,
             geography_key, currency_key, order_number, line_number,
             quantity, unit_price, cost_price, line_discount, line_gross, line_net,
             etl_batch_id)
        SELECT
            TRY_CAST(REPLACE(CONVERT(VARCHAR,TRY_CAST(o.order_date AS DATE),112),'','') AS INT),
            c.customer_key,
            p.product_key,
            ch.channel_key,
            g.geography_key,
            cu.currency_key,
            li.src_order_id,
            li.line_number,
            li.quantity,
            li.unit_price,
            p.cost_price,
            li.line_discount,
            li.unit_price * li.quantity,
            li.line_total,
            @BatchID
        FROM       stg.OrderItems  li
        JOIN       stg.Orders      o  ON o.src_order_id = li.src_order_id AND o.etl_batch_id = @BatchID
        JOIN       dim.Customer    c  ON c.customer_id   = o.customer_id   AND c.is_current = 1
        JOIN       dim.Product     p  ON p.product_sku   = li.product_sku  AND p.is_current = 1
        JOIN       dim.Channel     ch ON ch.channel_code  = o.channel
        JOIN       dim.Geography   g  ON g.region = o.region AND g.country = o.country
        JOIN       dim.Currency    cu ON cu.currency_code = o.currency_code
        WHERE      li.etl_batch_id = @BatchID;

        COMMIT TRANSACTION;
        PRINT 'Fact load complete – batch '+CAST(@BatchID AS VARCHAR);
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

-- ─────────────────────────────────────────────────────────────
--  MASTER ORCHESTRATOR  –  run this nightly
-- ─────────────────────────────────────────────────────────────
CREATE OR ALTER PROCEDURE etl.usp_RunDailyLoad
    @BatchID INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    IF @BatchID IS NULL
        SET @BatchID = CAST(CONVERT(VARCHAR,GETDATE(),112) AS INT);

    EXEC dim.usp_LoadCustomer  @BatchID;
    EXEC dim.usp_LoadProduct   @BatchID;
    EXEC fact.usp_LoadSalesOrders @BatchID;

    PRINT 'Daily ETL complete. Batch: ' + CAST(@BatchID AS VARCHAR);
END;
GO
