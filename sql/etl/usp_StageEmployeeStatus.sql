USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_StageEmployeeStatus
AS
BEGIN
    SET NOCOUNT ON;

    TRUNCATE TABLE stg.StatusMap;

    INSERT INTO stg.StatusMap (v1Status, v2Id)
    SELECT DISTINCT
        e.Status,
        COALESCE(
            -- Case-insensitive match against v2.EmployeeStatus.StatusName
            (SELECT Id FROM v2.EmployeeStatus
             WHERE StatusName = LTRIM(RTRIM(e.Status)) COLLATE SQL_Latin1_General_CP1_CI_AS),
            -- Fall back to 'Unknown' when no match exists
            (SELECT Id FROM v2.EmployeeStatus WHERE StatusName = 'Unknown')
        ) AS v2Id
    FROM v1.Employee e
    WHERE e.Status IS NOT NULL;
END;
GO
