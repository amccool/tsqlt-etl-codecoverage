USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_MigrateEmployees
AS
BEGIN
    SET NOCOUNT ON;

    -- Pass 1: insert all employees with ManagerId = NULL to avoid self-referential FK violations
    -- when a direct report appears before their manager in the source data.
    INSERT INTO v2.Employee
        (Id, FirstName, LastName, DepartmentId, JobTitleId,
         HireDate, TerminationDate, Email, ManagerId, StatusId, AnnualSalary)
    SELECT
        e.Id,
        e.FirstName,
        e.LastName,
        COALESCE(dm.v2Id,
            (SELECT TOP 1 Id FROM v2.Department ORDER BY Id)) AS DepartmentId,
        COALESCE(jm.v2Id,
            (SELECT TOP 1 Id FROM v2.JobTitle ORDER BY Id)) AS JobTitleId,
        e.HireDate,
        e.TerminationDate,
        e.Email,
        NULL,   -- ManagerId wired in pass 2
        COALESCE(sm.v2Id,
            (SELECT Id FROM v2.EmployeeStatus WHERE StatusName = 'Unknown')) AS StatusId,
        e.AnnualSalary
    FROM v1.Employee e
    LEFT JOIN stg.DepartmentMap dm ON dm.v1Name  = LTRIM(RTRIM(e.DepartmentName))
    LEFT JOIN stg.JobTitleMap   jm ON jm.v1Title = LTRIM(RTRIM(e.JobTitle))
    LEFT JOIN stg.StatusMap     sm ON sm.v1Status = e.Status;

    -- Pass 2: now that all employees exist in v2, wire up ManagerId references
    UPDATE v2e
    SET    v2e.ManagerId = v1e.ManagerId
    FROM   v2.Employee v2e
    JOIN   v1.Employee v1e ON v2e.Id = v1e.Id
    WHERE  v1e.ManagerId IS NOT NULL;

    -- Promote valid staged phone numbers into v2.EmployeePhone
    INSERT INTO v2.EmployeePhone (EmployeeId, PhoneTypeId, PhoneNumber, Extension)
    SELECT EmployeeId, PhoneTypeId, ParsedDigits, Extension
    FROM   stg.PhoneStaging
    WHERE  IsValid = 1;
END;
GO
