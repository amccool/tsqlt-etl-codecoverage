USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'MigratePayrollTests';
GO

-- TEST 1: single payroll row is copied exactly
CREATE OR ALTER PROCEDURE [MigratePayrollTests].[test_copies_single_payroll_row]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Payroll';
    EXEC tSQLt.FakeTable 'v2.Payroll';

    INSERT INTO v1.Payroll (Id, EmployeeId, PeriodStart, PeriodEnd,
                             GrossPay, Deductions, NetPay, ProcessedDate)
    VALUES (1, 42, '2024-01-01', '2024-01-15', 3000.00, 450.00, 2550.00, '2024-01-16');

    EXEC etl.usp_MigratePayroll;

    CREATE TABLE #Expected (Id INT, EmployeeId INT, PeriodStart DATE, PeriodEnd DATE,
                             GrossPay DECIMAL(12,2), Deductions DECIMAL(12,2),
                             NetPay DECIMAL(12,2), ProcessedDate DATE);
    INSERT INTO #Expected VALUES (1, 42, '2024-01-01', '2024-01-15', 3000.00, 450.00, 2550.00, '2024-01-16');

    EXEC tSQLt.AssertEqualsTable '#Expected', 'v2.Payroll';
END;
GO

-- TEST 2: all rows from v1 are migrated (count check)
CREATE OR ALTER PROCEDURE [MigratePayrollTests].[test_copies_multiple_payroll_rows]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Payroll';
    EXEC tSQLt.FakeTable 'v2.Payroll';

    INSERT INTO v1.Payroll (Id, EmployeeId, PeriodStart, PeriodEnd,
                             GrossPay, Deductions, NetPay, ProcessedDate)
    VALUES (1, 1, '2024-01-01','2024-01-15', 3000.00, 450.00, 2550.00, '2024-01-16'),
           (2, 1, '2024-01-16','2024-01-31', 3000.00, 450.00, 2550.00, '2024-02-01'),
           (3, 2, '2024-01-01','2024-01-15', 2500.00, 375.00, 2125.00, '2024-01-16');

    EXEC etl.usp_MigratePayroll;

    DECLARE @Count INT = (SELECT COUNT(*) FROM v2.Payroll);
    EXEC tSQLt.AssertEquals 3, @Count, 'All 3 payroll rows should be migrated';
END;
GO

-- TEST 3: DECIMAL precision is preserved exactly
CREATE OR ALTER PROCEDURE [MigratePayrollTests].[test_preserves_decimal_precision]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Payroll';
    EXEC tSQLt.FakeTable 'v2.Payroll';

    INSERT INTO v1.Payroll (Id, EmployeeId, PeriodStart, PeriodEnd,
                             GrossPay, Deductions, NetPay, ProcessedDate)
    VALUES (1, 7, '2024-01-01','2024-01-15', 4230.77, 1057.69, 3173.08, '2024-01-16');

    EXEC etl.usp_MigratePayroll;

    DECLARE @NetPay DECIMAL(12,2) = (SELECT NetPay FROM v2.Payroll WHERE Id = 1);
    EXEC tSQLt.AssertEquals 3173.08, @NetPay, 'Decimal precision must be preserved';
END;
GO
