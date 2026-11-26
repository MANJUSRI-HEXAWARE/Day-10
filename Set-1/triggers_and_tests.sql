/*
SET 1 - RETAIL PRICE CHANGE AUDIT

This single SQL file contains:
1. Demo table setup (product_price, price_audit, rejected_price_attempts)
2. AFTER UPDATE audit trigger using inserted/deleted (multi-row safe)
3. INSTEAD OF UPDATE trigger that blocks prices below cost and logs attempts
4. Single-row and multi-row test cases plus evidence queries

Assumed SQL Server columns:
product_price(ProductID, Price, CostPrice)
*/

-- Use your actual database if required:
-- USE RetailDB;
-- GO

/* -----------------------------------------------------------
   1. DEMO TABLES
   Skip table creation if your project already has equivalent
   tables. If so, make sure the column names match the triggers.
----------------------------------------------------------- */

IF OBJECT_ID('dbo.product_price', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.product_price
    (
        ProductID INT NOT NULL
            CONSTRAINT PK_product_price PRIMARY KEY,
        Price DECIMAL(12,2) NOT NULL,
        CostPrice DECIMAL(12,2) NOT NULL,
        CONSTRAINT CK_product_price_nonnegative
            CHECK (Price >= 0 AND CostPrice >= 0)
    );
END;
GO

IF OBJECT_ID('dbo.price_audit', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.price_audit
    (
        AuditID BIGINT IDENTITY(1,1) PRIMARY KEY,
        ProductID INT NOT NULL,
        OldPrice DECIMAL(12,2) NOT NULL,
        NewPrice DECIMAL(12,2) NOT NULL,
        ChangedBy SYSNAME NOT NULL,
        ChangedAt DATETIME2(7) NOT NULL
    );
END;
GO

IF OBJECT_ID('dbo.rejected_price_attempts', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.rejected_price_attempts
    (
        RejectionID BIGINT IDENTITY(1,1) PRIMARY KEY,
        ProductID INT NOT NULL,
        AttemptedPrice DECIMAL(12,2) NOT NULL,
        CostPrice DECIMAL(12,2) NOT NULL,
        AttemptedBy SYSNAME NOT NULL,
        AttemptedAt DATETIME2(7) NOT NULL,
        RejectionReason VARCHAR(200) NOT NULL
    );
END;
GO

/* -----------------------------------------------------------
   2. AFTER UPDATE TRIGGER
   Writes one audit row for each row whose Price changed.
   inserted = new row values; deleted = old row values.
----------------------------------------------------------- */

CREATE OR ALTER TRIGGER dbo.trg_product_price_AfterUpdate
ON dbo.product_price
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.price_audit
        (ProductID, OldPrice, NewPrice, ChangedBy, ChangedAt)
    SELECT
        d.ProductID,
        d.Price,
        i.Price,
        SUSER_SNAME(),
        SYSDATETIME()
    FROM inserted AS i
    INNER JOIN deleted AS d
        ON d.ProductID = i.ProductID
    WHERE i.Price <> d.Price;
END;
GO

/* -----------------------------------------------------------
   3. INSTEAD OF UPDATE TRIGGER
   - Invalid rows (Price < CostPrice) are not updated.
   - Each rejected attempt is written to rejected_price_attempts.
   - Valid rows are passed through to the base table.
   - The internal UPDATE performed by an INSTEAD OF trigger does
     not recursively invoke this same INSTEAD OF trigger; the
     AFTER UPDATE audit trigger records successful price changes.

   If a multi-row statement contains both valid and invalid rows,
   valid rows are applied and invalid rows are rejected/logged.
----------------------------------------------------------- */

CREATE OR ALTER TRIGGER dbo.trg_product_price_InsteadOfUpdate
ON dbo.product_price
INSTEAD OF UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Log all attempted rows where the requested price is below cost.
    INSERT INTO dbo.rejected_price_attempts
        (ProductID, AttemptedPrice, CostPrice,
         AttemptedBy, AttemptedAt, RejectionReason)
    SELECT
        i.ProductID,
        i.Price,
        i.CostPrice,
        SUSER_SNAME(),
        SYSDATETIME(),
        'Price cannot be lower than cost price.'
    FROM inserted AS i
    WHERE i.Price < i.CostPrice;

    -- Apply only valid rows. Updating the base table fires the
    -- AFTER UPDATE trigger, which writes the successful price audit.
    UPDATE p
    SET
        p.Price = i.Price,
        p.CostPrice = i.CostPrice
    FROM dbo.product_price AS p
    INNER JOIN inserted AS i
        ON i.ProductID = p.ProductID
    WHERE i.Price >= i.CostPrice;
END;
GO

/* -----------------------------------------------------------
   4. TEST DATA
   Insert demo rows only when the table is empty.
----------------------------------------------------------- */

IF NOT EXISTS (SELECT 1 FROM dbo.product_price)
BEGIN
    INSERT INTO dbo.product_price (ProductID, Price, CostPrice)
    VALUES
        (1, 100.00, 60.00),
        (2, 200.00, 120.00),
        (3, 300.00, 180.00),
        (4, 400.00, 250.00);
END;
GO

/* -----------------------------------------------------------
   5. SINGLE-ROW UPDATE TEST
   Product 1: valid price change (100 -> 110).
----------------------------------------------------------- */

UPDATE dbo.product_price
SET Price = 110.00
WHERE ProductID = 1;

SELECT 'Single-row test: current product price' AS Evidence;
SELECT ProductID, Price, CostPrice
FROM dbo.product_price
WHERE ProductID = 1;

SELECT 'Single-row test: audit row' AS Evidence;
SELECT TOP (1) *
FROM dbo.price_audit
WHERE ProductID = 1
ORDER BY AuditID DESC;
GO

/* -----------------------------------------------------------
   6. MULTI-ROW UPDATE TEST
   Products 2 and 3: both valid price changes.
----------------------------------------------------------- */

UPDATE dbo.product_price
SET Price = Price + 10.00
WHERE ProductID IN (2, 3);

SELECT 'Multi-row test: current product prices' AS Evidence;
SELECT ProductID, Price, CostPrice
FROM dbo.product_price
WHERE ProductID IN (2, 3);

SELECT 'Multi-row test: audit rows' AS Evidence;
SELECT TOP (2) *
FROM dbo.price_audit
WHERE ProductID IN (2, 3)
ORDER BY AuditID DESC;
GO

/* -----------------------------------------------------------
   7. REJECTED PRICE TEST
   Product 4: attempted price 200 is below cost 250.
   The attempt should be logged and the stored price should
   remain unchanged.
----------------------------------------------------------- */

UPDATE dbo.product_price
SET Price = 200.00
WHERE ProductID = 4;

SELECT 'Rejected test: stored price remains unchanged' AS Evidence;
SELECT ProductID, Price, CostPrice
FROM dbo.product_price
WHERE ProductID = 4;

SELECT 'Rejected test: rejected attempt is logged' AS Evidence;
SELECT TOP (1) *
FROM dbo.rejected_price_attempts
WHERE ProductID = 4
ORDER BY RejectionID DESC;
GO

/* -----------------------------------------------------------
   8. MULTI-ROW MIXED TEST
   Product 1 is valid; Product 4 is invalid.
   Product 1 should update and be audited; Product 4 should
   remain unchanged and have a rejected-attempt log.
----------------------------------------------------------- */

UPDATE dbo.product_price
SET Price =
    CASE
        WHEN ProductID = 1 THEN 120.00
        WHEN ProductID = 4 THEN 210.00
    END
WHERE ProductID IN (1, 4);

SELECT 'Mixed multi-row test: resulting product prices' AS Evidence;
SELECT ProductID, Price, CostPrice
FROM dbo.product_price
WHERE ProductID IN (1, 4);

SELECT 'Mixed multi-row test: successful price audit' AS Evidence;
SELECT TOP (10) *
FROM dbo.price_audit
WHERE ProductID IN (1, 4)
ORDER BY AuditID DESC;

SELECT 'Mixed multi-row test: rejected attempts' AS Evidence;
SELECT TOP (10) *
FROM dbo.rejected_price_attempts
WHERE ProductID IN (1, 4)
ORDER BY RejectionID DESC;
GO

/* End of test evidence.
   Expected:
   - Valid single/multi-row price changes appear in price_audit.
   - A price below cost is not applied.
   - Rejected attempts appear in rejected_price_attempts.
*/
