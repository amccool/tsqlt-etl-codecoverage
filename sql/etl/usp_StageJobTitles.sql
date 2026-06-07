USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_StageJobTitles
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO v2.JobTitle (Title)
    SELECT DISTINCT LTRIM(RTRIM(JobTitle))
    FROM v1.Employee
    WHERE JobTitle IS NOT NULL
      AND LTRIM(RTRIM(JobTitle)) <> ''
      AND LTRIM(RTRIM(JobTitle)) NOT IN (SELECT Title FROM v2.JobTitle);

    TRUNCATE TABLE stg.JobTitleMap;

    INSERT INTO stg.JobTitleMap (v1Title, v2Id)
    SELECT src.CleanTitle, jt.Id
    FROM (
        SELECT DISTINCT LTRIM(RTRIM(JobTitle)) AS CleanTitle
        FROM v1.Employee
        WHERE JobTitle IS NOT NULL
          AND LTRIM(RTRIM(JobTitle)) <> ''
    ) src
    JOIN v2.JobTitle jt ON jt.Title = src.CleanTitle;
END;
GO
