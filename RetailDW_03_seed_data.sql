-- ============================================================
--  RetailDW  –  Sample / Seed Data
--  Populates staging then runs ETL to demonstrate full flow
-- ============================================================
USE RetailDW;
GO

-- Populate Date dimension
EXEC dim.usp_LoadDateDimension @StartDate='2023-01-01', @EndDate='2025-12-31';
GO

-- ── Channels (static lookup)
INSERT INTO dim.Channel (channel_code, channel_name, channel_group) VALUES
('WEB',       'Web Store',     'Online'),
('APP',        'Mobile App',   'Online'),
('B2B',        'B2B Portal',   'B2B'),
('INSTORE',    'In Store',     'In-Store'),
('WHOLESALE',  'Wholesale',    'B2B');
GO

-- ── Staging: Customers
INSERT INTO stg.Customers VALUES
('C001','Alice','Mwangi','alice@email.com','+254700001','Nairobi','Kenya','Premium','2022-03-15',1),
('C002','Brian','Otieno','brian@email.com','+254700002','Mombasa','Kenya','Standard','2022-07-22',1),
('C003','Clara','Njoki','clara@email.com','+254700003','Kisumu','Kenya','Standard','2023-01-10',1),
('C004','David','Smith','david@email.com','+4477001','London','UK','Premium','2021-11-05',1),
('C005','Eva','Müller','eva@email.com','+4930001','Berlin','Germany','Standard','2023-04-18',1);
GO

-- ── Staging: Products
INSERT INTO stg.Products VALUES
('SKU-LAPTOP-001','ProBook 15 Laptop','Electronics','Laptops','TechBrand','SUP-001',45000,75000,'Y',1),
('SKU-PHONE-001', 'SmartX Pro Phone', 'Electronics','Phones',  'TechBrand','SUP-001',25000,45000,'Y',1),
('SKU-DESK-001',  'Executive Desk',   'Furniture',  'Office',  'FurniCo', 'SUP-002', 8000,18000,'Y',1),
('SKU-CHAIR-001', 'ErgoChair Plus',   'Furniture',  'Seating', 'FurniCo', 'SUP-002', 5000,12000,'Y',1),
('SKU-BOOK-001',  'Data Engineering 101','Books',   'Technical','PubHouse','SUP-003',  300, 1200,'Y',1);
GO

EXEC dim.usp_LoadCustomer @BatchID=1;
EXEC dim.usp_LoadProduct  @BatchID=1;
GO

-- ── Staging: Orders
INSERT INTO stg.Orders VALUES
('ORD-0001','C001','2024-01-15','2024-01-18','COMPLETED','WEB','East Africa','KES',76200,0,   9144,76200,1),
('ORD-0002','C002','2024-02-03','2024-02-07','COMPLETED','APP','East Africa','KES',45000,2250,5130,47880,1),
('ORD-0003','C003','2024-02-20','2024-02-25','COMPLETED','WEB','East Africa','KES',13200,0,   1584,13200,1),
('ORD-0004','C004','2024-03-08','2024-03-12','COMPLETED','WEB','Europe',     'GBP',  620,31,   71.9,620,1),
('ORD-0005','C005','2024-04-01','2024-04-05','COMPLETED','APP','Europe',     'EUR',  390,0,    46.8,390,1),
('ORD-0006','C001','2024-04-20','2024-04-23','COMPLETED','WEB','East Africa','KES',12000,600, 1368,12000,1),
('ORD-0007','C002','2024-05-11','2024-05-15','COMPLETED','APP','East Africa','KES',75000,3750,8550,75000,1),
('ORD-0008','C004','2024-06-01','2024-06-05','COMPLETED','B2B','Europe',     'GBP', 2400,120, 274, 2400,1);
GO

-- ── Staging: Order Line Items
INSERT INTO stg.OrderItems VALUES
('ORD-0001',1,'SKU-LAPTOP-001',1,75000,0,     75000,1),
('ORD-0001',2,'SKU-BOOK-001',  1, 1200,0,      1200,1),
('ORD-0002',1,'SKU-PHONE-001', 1,45000,2250,  42750,1),
('ORD-0003',1,'SKU-CHAIR-001', 1,12000,0,     12000,1),
('ORD-0003',2,'SKU-BOOK-001',  1, 1200,0,      1200,1),
('ORD-0004',1,'SKU-BOOK-001',  2, 1200,31,      2369,1),
('ORD-0005',1,'SKU-BOOK-001',  1, 1200,0,      1200,1),
('ORD-0005',2,'SKU-CHAIR-001', 1,12000,0,     12000,1),
('ORD-0006',1,'SKU-DESK-001',  1,18000,600,   17400,1),
('ORD-0007',1,'SKU-LAPTOP-001',1,75000,3750,  71250,1),
('ORD-0008',1,'SKU-DESK-001',  2,18000,120,   35880,1),
('ORD-0008',2,'SKU-CHAIR-001', 2,12000,0,     24000,1);
GO

EXEC fact.usp_LoadSalesOrders @BatchID=1;
GO

PRINT 'Seed data loaded successfully.';
