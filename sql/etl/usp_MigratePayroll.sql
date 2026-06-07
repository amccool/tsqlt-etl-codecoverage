USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_MigratePayroll
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO v2.Payroll
        (Id, EmployeeId, PeriodStart, PeriodEnd, GrossPay, Deductions, NetPay, ProcessedDate)
    SELECT
        Id, EmployeeId, PeriodStart, PeriodEnd, GrossPay, Deductions, NetPay, ProcessedDate
    FROM v1.Payroll;
END;
GO
