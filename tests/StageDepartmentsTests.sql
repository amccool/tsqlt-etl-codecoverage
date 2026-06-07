USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'StageDepartmentsTests';
GO

-- TEST 1: two employees with same dept name → one v2.Department row
CREATE OR ALTER PROCEDURE [StageDepartmentsTests].[test_creates_distinct_department_rows]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Department', @Identity = 1;
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';

    INSERT INTO v1.Employee (Id, DepartmentName, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, 'Engineering', 'Alice', 'Smith', '2020-01-01', 80000, 'Active'),
           (2, 'Engineering', 'Bob',   'Jones', '2021-01-01', 75000, 'Active'),
           (3, 'HR',          'Carol', 'Davis', '2019-01-01', 70000, 'Active');

    EXEC etl.usp_StageDepartments;

    CREATE TABLE #Expected (Name VARCHAR(100));
    INSERT INTO #Expected VALUES ('Engineering'), ('HR');

    EXEC tSQLt.AssertEqualsTable '#Expected', 'v2.Department';
END;
GO

-- TEST 2: leading/trailing spaces are trimmed and treated as the same dept
CREATE OR ALTER PROCEDURE [StageDepartmentsTests].[test_trims_whitespace_in_department_names]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Department', @Identity = 1;
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';

    INSERT INTO v1.Employee (Id, DepartmentName, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, '  Engineering  ', 'Alice', 'Smith', '2020-01-01', 80000, 'Active'),
           (2, 'Engineering',     'Bob',   'Jones', '2021-01-01', 75000, 'Active');

    EXEC etl.usp_StageDepartments;

    DECLARE @Count INT = (SELECT COUNT(*) FROM v2.Department);
    EXEC tSQLt.AssertEquals 1, @Count, 'Trimmed duplicate names should produce one row';
END;
GO

-- TEST 3: NULL and empty-string dept names are not inserted
CREATE OR ALTER PROCEDURE [StageDepartmentsTests].[test_skips_null_and_empty_department_names]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Department', @Identity = 1;
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';

    INSERT INTO v1.Employee (Id, DepartmentName, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, NULL, 'Alice', 'Smith', '2020-01-01', 80000, 'Active'),
           (2, '',   'Bob',   'Jones', '2021-01-01', 75000, 'Active');

    EXEC etl.usp_StageDepartments;

    DECLARE @Count INT = (SELECT COUNT(*) FROM v2.Department);
    EXEC tSQLt.AssertEquals 0, @Count, 'NULL and empty department names must not be inserted';
END;
GO

-- TEST 4: stg.DepartmentMap is populated with a mapping entry after staging
CREATE OR ALTER PROCEDURE [StageDepartmentsTests].[test_populates_department_map]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Department', @Identity = 1;
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';

    INSERT INTO v1.Employee (Id, DepartmentName, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, 'Engineering', 'Alice', 'Smith', '2020-01-01', 80000, 'Active');

    EXEC etl.usp_StageDepartments;

    DECLARE @MapCount INT = (SELECT COUNT(*) FROM stg.DepartmentMap WHERE v1Name = 'Engineering');
    EXEC tSQLt.AssertEquals 1, @MapCount, 'Should have one mapping entry for Engineering';
END;
GO
