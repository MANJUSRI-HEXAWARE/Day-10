IF DB_ID('BankAccountGuardDB') IS NULL
    CREATE DATABASE BankAccountGuardDB;
GO

USE BankAccountGuardDB;
GO

-- Task 1
IF OBJECT_ID('dbo.accounts_view', 'V') IS NOT NULL DROP VIEW dbo.accounts_view;
IF OBJECT_ID('dbo.account_transaction_audit', 'U') IS NOT NULL DROP TABLE dbo.account_transaction_audit;
IF OBJECT_ID('dbo.account_transaction', 'U') IS NOT NULL DROP TABLE dbo.account_transaction;
IF OBJECT_ID('dbo.accounts', 'U') IS NOT NULL DROP TABLE dbo.accounts;
GO

CREATE TABLE dbo.accounts
(
    account_id INT PRIMARY KEY,
    account_type VARCHAR(20) NOT NULL,
    balance DECIMAL(12,2) NOT NULL,
    CONSTRAINT CK_accounts_account_type CHECK (account_type IN ('Savings', 'Current')),
    CONSTRAINT CK_accounts_balance CHECK (balance >= 0)
);
GO

CREATE TABLE dbo.account_transaction
(
    transaction_id INT IDENTITY(1,1) PRIMARY KEY,
    account_id INT NOT NULL,
    transaction_type VARCHAR(20) NOT NULL,
    amount DECIMAL(12,2) NOT NULL,
    transaction_date DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    CONSTRAINT FK_account_transaction_accounts FOREIGN KEY (account_id) REFERENCES dbo.accounts(account_id),
    CONSTRAINT CK_account_transaction_type CHECK (transaction_type IN ('Deposit', 'Withdrawal')),
    CONSTRAINT CK_account_transaction_amount CHECK (amount > 0)
);
GO

CREATE TABLE dbo.account_transaction_audit
(
    audit_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    transaction_id INT NOT NULL,
    change_type VARCHAR(10) NOT NULL,
    old_account_id INT NULL,
    new_account_id INT NULL,
    old_transaction_type VARCHAR(20) NULL,
    new_transaction_type VARCHAR(20) NULL,
    old_amount DECIMAL(12,2) NULL,
    new_amount DECIMAL(12,2) NULL,
    old_transaction_date DATETIME2 NULL,
    new_transaction_date DATETIME2 NULL,
    changed_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    changed_by SYSNAME NOT NULL DEFAULT ORIGINAL_LOGIN()
);
GO

CREATE OR ALTER TRIGGER dbo.trg_account_transaction_audit
ON dbo.account_transaction
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.account_transaction_audit
    (
        transaction_id,
        change_type,
        old_account_id,
        new_account_id,
        old_transaction_type,
        new_transaction_type,
        old_amount,
        new_amount,
        old_transaction_date,
        new_transaction_date
    )
    SELECT
        COALESCE(i.transaction_id, d.transaction_id),
        CASE
            WHEN d.transaction_id IS NULL THEN 'INSERT'
            WHEN i.transaction_id IS NULL THEN 'DELETE'
            ELSE 'UPDATE'
        END,
        d.account_id,
        i.account_id,
        d.transaction_type,
        i.transaction_type,
        d.amount,
        i.amount,
        d.transaction_date,
        i.transaction_date
    FROM inserted AS i
    FULL OUTER JOIN deleted AS d
        ON i.transaction_id = d.transaction_id;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_audit_no_change
ON dbo.account_transaction_audit
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    THROW 51001, 'Audit records are immutable and cannot be changed or deleted.', 1;
END;
GO

INSERT INTO dbo.accounts (account_id, account_type, balance)
VALUES
(1, 'Savings', 5000.00),
(2, 'Savings', 8000.00),
(3, 'Savings', 3000.00),
(4, 'Current', 10000.00),
(5, 'Savings', 2500.00);
GO

INSERT INTO dbo.account_transaction (account_id, transaction_type, amount)
VALUES
(1, 'Deposit', 1000.00),
(2, 'Withdrawal', 500.00);
GO

UPDATE dbo.account_transaction
SET amount = 750.00
WHERE transaction_id = 2;
GO

DELETE FROM dbo.account_transaction
WHERE transaction_id = 1;
GO

SELECT * FROM dbo.account_transaction_audit ORDER BY audit_id;
GO

-- Task 2
CREATE OR ALTER VIEW dbo.accounts_view
AS
SELECT account_id, account_type, balance
FROM dbo.accounts;
GO

CREATE OR ALTER TRIGGER dbo.trg_accounts_view_update
ON dbo.accounts_view
INSTEAD OF UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS
    (
        SELECT 1
        FROM inserted
        WHERE account_type = 'Savings'
          AND balance < 0
    )
    BEGIN
        THROW 51002, 'Savings account balance cannot be negative. Update rejected.', 1;
    END;

    UPDATE a
    SET
        a.account_type = i.account_type,
        a.balance = i.balance
    FROM dbo.accounts AS a
    INNER JOIN inserted AS i
        ON a.account_id = i.account_id;
END;
GO

-- Task 3
BEGIN TRY
    UPDATE dbo.accounts_view
    SET balance = CASE account_id
        WHEN 1 THEN 5500.00
        WHEN 2 THEN 7500.00
        WHEN 3 THEN 3200.00
        WHEN 4 THEN 11000.00
        WHEN 5 THEN -100.00
    END
    WHERE account_id IN (1, 2, 3, 4, 5);

    SELECT 'Batch update completed' AS result;
END TRY
BEGIN CATCH
    SELECT
        ERROR_NUMBER() AS error_number,
        ERROR_MESSAGE() AS error_message,
        'The complete batch was rejected.' AS result;
END CATCH;
GO

SELECT account_id, account_type, balance
FROM dbo.accounts
WHERE account_id IN (1, 2, 3, 4, 5)
ORDER BY account_id;
GO

UPDATE dbo.accounts_view
SET balance = CASE account_id
    WHEN 1 THEN 5500.00
    WHEN 2 THEN 7500.00
    WHEN 3 THEN 3200.00
    WHEN 4 THEN 11000.00
    WHEN 5 THEN 2600.00
END
WHERE account_id IN (1, 2, 3, 4, 5);
GO

SELECT account_id, account_type, balance
FROM dbo.accounts
WHERE account_id IN (1, 2, 3, 4, 5)
ORDER BY account_id;
GO

-- Task 4
SELECT
    name,
    is_recursive_triggers_on
FROM sys.databases
WHERE database_id = DB_ID();
GO

EXEC sp_configure 'nested triggers';
GO

CREATE TABLE dbo.trigger_demo
(
    demo_id INT PRIMARY KEY,
    demo_value INT NOT NULL
);
GO

CREATE TABLE dbo.trigger_demo_log
(
    log_id INT IDENTITY(1,1) PRIMARY KEY,
    demo_id INT NOT NULL,
    logged_at DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);
GO

CREATE OR ALTER TRIGGER dbo.trg_trigger_demo_after_update
ON dbo.trigger_demo
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF TRIGGER_NESTLEVEL() > 1
        RETURN;

    INSERT INTO dbo.trigger_demo_log (demo_id)
    SELECT demo_id
    FROM inserted;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_trigger_demo_log_after_insert
ON dbo.trigger_demo_log
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF TRIGGER_NESTLEVEL() > 2
        RETURN;

    PRINT 'A nested trigger fired after a log row was inserted.';
END;
GO

INSERT INTO dbo.trigger_demo (demo_id, demo_value)
VALUES (1, 10);
GO

UPDATE dbo.trigger_demo
SET demo_value = 20
WHERE demo_id = 1;
GO

SELECT * FROM dbo.trigger_demo_log;
GO

ALTER DATABASE BankAccountGuardDB SET RECURSIVE_TRIGGERS OFF;
GO

EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
EXEC sp_configure 'nested triggers', 0;
RECONFIGURE;
GO

SELECT
    name,
    is_recursive_triggers_on
FROM sys.databases
WHERE database_id = DB_ID();
GO

EXEC sp_configure 'nested triggers';
GO
