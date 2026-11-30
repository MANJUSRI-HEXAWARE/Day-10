IF DB_ID('HospitalBedCapacityDB') IS NULL
    CREATE DATABASE HospitalBedCapacityDB;
GO

USE HospitalBedCapacityDB;
GO

IF OBJECT_ID('dbo.admission_audit', 'U') IS NOT NULL DROP TABLE dbo.admission_audit;
IF OBJECT_ID('dbo.admission', 'U') IS NOT NULL DROP TABLE dbo.admission;
IF OBJECT_ID('dbo.ward', 'U') IS NOT NULL DROP TABLE dbo.ward;
GO

CREATE TABLE dbo.ward
(
    ward_id INT PRIMARY KEY,
    ward_name VARCHAR(100) NOT NULL,
    bed_capacity INT NOT NULL,
    CONSTRAINT CK_ward_bed_capacity CHECK (bed_capacity > 0)
);
GO

CREATE TABLE dbo.admission
(
    admission_id INT IDENTITY(1,1) PRIMARY KEY,
    ward_id INT NOT NULL,
    patient_name VARCHAR(100) NOT NULL,
    admission_date DATETIME2 NOT NULL CONSTRAINT DF_admission_date DEFAULT SYSDATETIME(),
    admission_status VARCHAR(20) NOT NULL CONSTRAINT DF_admission_status DEFAULT 'Admitted',
    CONSTRAINT FK_admission_ward FOREIGN KEY (ward_id) REFERENCES dbo.ward(ward_id),
    CONSTRAINT CK_admission_status CHECK (admission_status IN ('Admitted', 'Discharged'))
);
GO

CREATE TABLE dbo.admission_audit
(
    audit_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    admission_id INT NOT NULL,
    change_type VARCHAR(10) NOT NULL,
    old_ward_id INT NULL,
    new_ward_id INT NULL,
    old_patient_name VARCHAR(100) NULL,
    new_patient_name VARCHAR(100) NULL,
    old_admission_date DATETIME2 NULL,
    new_admission_date DATETIME2 NULL,
    old_admission_status VARCHAR(20) NULL,
    new_admission_status VARCHAR(20) NULL,
    changed_at DATETIME2 NOT NULL CONSTRAINT DF_admission_audit_changed_at DEFAULT SYSDATETIME(),
    changed_by SYSNAME NOT NULL CONSTRAINT DF_admission_audit_changed_by DEFAULT ORIGINAL_LOGIN()
);
GO

INSERT INTO dbo.ward (ward_id, ward_name, bed_capacity)
VALUES
(1, 'General Ward', 2),
(2, 'ICU', 2),
(3, 'Maternity Ward', 4);
GO

-- Task 1
CREATE OR ALTER TRIGGER dbo.trg_admission_capacity
ON dbo.admission
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @affected_wards TABLE
    (
        ward_id INT PRIMARY KEY
    );

    INSERT INTO @affected_wards (ward_id)
    SELECT ward_id FROM inserted
    UNION
    SELECT ward_id FROM deleted;

    DECLARE @locked_wards INT;

    SELECT @locked_wards = COUNT(*)
    FROM dbo.ward AS w WITH (UPDLOCK, HOLDLOCK)
    INNER JOIN @affected_wards AS aw
        ON aw.ward_id = w.ward_id;

    IF EXISTS
    (
        SELECT 1
        FROM @affected_wards AS aw
        INNER JOIN dbo.ward AS w
            ON w.ward_id = aw.ward_id
        CROSS APPLY
        (
            SELECT COUNT_BIG(*) AS occupied_beds
            FROM dbo.admission AS a
            WHERE a.ward_id = aw.ward_id
              AND a.admission_status = 'Admitted'
        ) AS occupancy
        WHERE occupancy.occupied_beds > w.bed_capacity
    )
    BEGIN
        THROW 51101, 'Admission rejected: the ward has reached its bed capacity.', 1;
    END;
END;
GO

-- Task 2
CREATE OR ALTER TRIGGER dbo.trg_admission_audit
ON dbo.admission
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO dbo.admission_audit
    (
        admission_id,
        change_type,
        old_ward_id,
        new_ward_id,
        old_patient_name,
        new_patient_name,
        old_admission_date,
        new_admission_date,
        old_admission_status,
        new_admission_status
    )
    SELECT
        COALESCE(i.admission_id, d.admission_id),
        CASE
            WHEN d.admission_id IS NULL THEN 'INSERT'
            WHEN i.admission_id IS NULL THEN 'DELETE'
            ELSE 'UPDATE'
        END,
        d.ward_id,
        i.ward_id,
        d.patient_name,
        i.patient_name,
        d.admission_date,
        i.admission_date,
        d.admission_status,
        i.admission_status
    FROM inserted AS i
    FULL OUTER JOIN deleted AS d
        ON i.admission_id = d.admission_id;
END;
GO

-- Task 3
BEGIN TRY
    INSERT INTO dbo.admission (ward_id, patient_name)
    VALUES
    (1, 'Patient A'),
    (1, 'Patient B'),
    (1, 'Patient C');

    SELECT 'Unexpected: multi-row insert succeeded' AS test_result;
END TRY
BEGIN CATCH
    SELECT
        ERROR_NUMBER() AS error_number,
        ERROR_MESSAGE() AS error_message,
        'Expected: the complete INSERT statement was rejected.' AS test_result;
END CATCH;
GO

SELECT
    w.ward_id,
    w.ward_name,
    w.bed_capacity,
    COUNT(a.admission_id) AS occupied_beds
FROM dbo.ward AS w
LEFT JOIN dbo.admission AS a
    ON a.ward_id = w.ward_id
   AND a.admission_status = 'Admitted'
GROUP BY w.ward_id, w.ward_name, w.bed_capacity
ORDER BY w.ward_id;
GO

INSERT INTO dbo.admission (ward_id, patient_name)
VALUES
(1, 'Patient D'),
(1, 'Patient E');
GO

UPDATE dbo.admission
SET patient_name = 'Patient D Updated'
WHERE admission_id = 1;
GO

UPDATE dbo.admission
SET admission_status = 'Discharged'
WHERE admission_id = 2;
GO

DELETE FROM dbo.admission
WHERE admission_id = 1;
GO

SELECT *
FROM dbo.admission_audit
ORDER BY audit_id;
GO

SELECT
    change_type,
    COUNT(*) AS audit_entries
FROM dbo.admission_audit
GROUP BY change_type
ORDER BY change_type;
GO

-- Task 4
SELECT
    'CHECK constraint' AS option_name,
    'Use for simple row-level rules such as bed_capacity > 0.' AS suitable_when
UNION ALL
SELECT
    'Stored procedure',
    'Use when admissions can be restricted to one controlled database operation with validation and transaction handling.'
UNION ALL
SELECT
    'Trigger',
    'Use when the rule must also protect the table from direct INSERT or UPDATE statements issued by different clients.';
GO
