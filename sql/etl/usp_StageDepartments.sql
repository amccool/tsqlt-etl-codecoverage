USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_StageDepartments
AS
BEGIN
    SET NOCOUNT ON;

    -- Insert distinct, trimmed department names not already in v2
    INSERT INTO v2.Department (Name)
    SELECT DISTINCT LTRIM(RTRIM(DepartmentName))
    FROM v1.Employee
    WHERE DepartmentName IS NOT NULL
      AND LTRIM(RTRIM(DepartmentName)) <> ''
      AND LTRIM(RTRIM(DepartmentName)) NOT IN (SELECT Name FROM v2.Department);

    -- Rebuild the mapping from v1 free-text → v2 PK
    TRUNCATE TABLE stg.DepartmentMap;

    INSERT INTO stg.DepartmentMap (v1Name, v2Id)
    SELECT src.CleanName, d.Id
    FROM (
        SELECT DISTINCT LTRIM(RTRIM(DepartmentName)) AS CleanName
        FROM v1.Employee
        WHERE DepartmentName IS NOT NULL
          AND LTRIM(RTRIM(DepartmentName)) <> ''
    ) src
    JOIN v2.Department d ON d.Name = src.CleanName;
END;
GO
