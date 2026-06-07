USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'StageJobTitlesTests';
GO

-- TEST 1: two employees with same title → one v2.JobTitle row
CREATE OR ALTER PROCEDURE [StageJobTitlesTests].[test_creates_distinct_job_title_rows]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.JobTitle', @Identity = 1;
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';

    INSERT INTO v1.Employee (Id, JobTitle, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, 'Software Engineer', 'Alice', 'Smith', '2020-01-01', 80000, 'Active'),
           (2, 'Software Engineer', 'Bob',   'Jones', '2021-01-01', 75000, 'Active'),
           (3, 'Manager',           'Carol', 'Davis', '2019-01-01', 95000, 'Active');

    EXEC etl.usp_StageJobTitles;

    CREATE TABLE #Expected (Title VARCHAR(100));
    INSERT INTO #Expected VALUES ('Software Engineer'), ('Manager');

    EXEC tSQLt.AssertEqualsTable '#Expected', 'v2.JobTitle';
END;
GO

-- TEST 2: NULL job titles are not inserted
CREATE OR ALTER PROCEDURE [StageJobTitlesTests].[test_skips_null_job_titles]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.JobTitle', @Identity = 1;
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';

    INSERT INTO v1.Employee (Id, JobTitle, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, NULL, 'Alice', 'Smith', '2020-01-01', 80000, 'Active');

    EXEC etl.usp_StageJobTitles;

    DECLARE @Count INT = (SELECT COUNT(*) FROM v2.JobTitle);
    EXEC tSQLt.AssertEquals 0, @Count, 'NULL job titles should not be inserted';
END;
GO

-- TEST 3: stg.JobTitleMap has a mapping entry after staging
CREATE OR ALTER PROCEDURE [StageJobTitlesTests].[test_populates_job_title_map]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.JobTitle', @Identity = 1;
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';

    INSERT INTO v1.Employee (Id, JobTitle, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, 'Accountant', 'Alice', 'Smith', '2020-01-01', 70000, 'Active');

    EXEC etl.usp_StageJobTitles;

    DECLARE @MapCount INT = (SELECT COUNT(*) FROM stg.JobTitleMap WHERE v1Title = 'Accountant');
    EXEC tSQLt.AssertEquals 1, @MapCount, 'Should have one mapping entry for Accountant';
END;
GO
