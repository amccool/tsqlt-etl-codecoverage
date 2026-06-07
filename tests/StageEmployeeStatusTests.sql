USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'StageEmployeeStatusTests';
GO

-- TEST 1: exact-match status maps to the correct v2.EmployeeStatus row
CREATE OR ALTER PROCEDURE [StageEmployeeStatusTests].[test_maps_exact_match_status]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';

    INSERT INTO v2.EmployeeStatus (Id, StatusName) VALUES (1, 'Active'), (4, 'Unknown');

    INSERT INTO v1.Employee (Id, Status, FirstName, LastName, HireDate, AnnualSalary)
    VALUES (1, 'Active', 'Alice', 'Smith', '2020-01-01', 80000);

    EXEC etl.usp_StageEmployeeStatus;

    DECLARE @MappedId INT = (SELECT v2Id FROM stg.StatusMap WHERE v1Status = 'Active');
    EXEC tSQLt.AssertEquals 1, @MappedId, 'Active should map to v2.EmployeeStatus id 1';
END;
GO

-- TEST 2: unrecognised status falls back to Unknown (id 4)
CREATE OR ALTER PROCEDURE [StageEmployeeStatusTests].[test_unmapped_status_falls_back_to_unknown]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';

    INSERT INTO v2.EmployeeStatus (Id, StatusName) VALUES (1, 'Active'), (4, 'Unknown');

    INSERT INTO v1.Employee (Id, Status, FirstName, LastName, HireDate, AnnualSalary)
    VALUES (1, 'WFH', 'Bob', 'Jones', '2020-01-01', 80000);

    EXEC etl.usp_StageEmployeeStatus;

    DECLARE @MappedId INT = (SELECT v2Id FROM stg.StatusMap WHERE v1Status = 'WFH');
    EXEC tSQLt.AssertEquals 4, @MappedId, 'Unrecognised status should fall back to Unknown (id 4)';
END;
GO

-- TEST 3: case-insensitive match — lowercase 'active' maps to Active (id 1)
CREATE OR ALTER PROCEDURE [StageEmployeeStatusTests].[test_maps_case_insensitive_status]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';

    INSERT INTO v2.EmployeeStatus (Id, StatusName) VALUES (1, 'Active'), (4, 'Unknown');

    INSERT INTO v1.Employee (Id, Status, FirstName, LastName, HireDate, AnnualSalary)
    VALUES (1, 'active', 'Nathan', 'Harris', '2023-01-09', 85000);

    EXEC etl.usp_StageEmployeeStatus;

    DECLARE @MappedId INT = (SELECT v2Id FROM stg.StatusMap WHERE v1Status = 'active');
    EXEC tSQLt.AssertEquals 1, @MappedId, 'Lowercase active should map to id 1 (case-insensitive)';
END;
GO
