USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'MigrateEmployeesTests';
GO

-- TEST 1: employee is migrated with correct FK lookups for dept, title, status
CREATE OR ALTER PROCEDURE [MigrateEmployeesTests].[test_migrates_employee_with_correct_fk_lookups]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Employee';
    EXEC tSQLt.FakeTable 'v2.EmployeePhone';
    EXEC tSQLt.FakeTable 'v2.Department';
    EXEC tSQLt.FakeTable 'v2.JobTitle';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v2.Department     (Id, Name)       VALUES (10, 'Engineering');
    INSERT INTO v2.JobTitle       (Id, Title)      VALUES (20, 'Software Engineer');
    INSERT INTO v2.EmployeeStatus (Id, StatusName)  VALUES (1,  'Active'), (4, 'Unknown');
    INSERT INTO stg.DepartmentMap (v1Name,  v2Id)  VALUES ('Engineering', 10);
    INSERT INTO stg.JobTitleMap   (v1Title, v2Id)  VALUES ('Software Engineer', 20);
    INSERT INTO stg.StatusMap     (v1Status,v2Id)  VALUES ('Active', 1);

    INSERT INTO v1.Employee (Id, FirstName, LastName, DepartmentName, JobTitle,
                              HireDate, Email, ManagerId, AnnualSalary, Status)
    VALUES (1, 'Alice', 'Smith', 'Engineering', 'Software Engineer',
            '2020-01-01', 'alice@example.com', NULL, 80000, 'Active');

    EXEC etl.usp_MigrateEmployees;

    DECLARE @DeptId   INT = (SELECT DepartmentId FROM v2.Employee WHERE Id = 1);
    DECLARE @TitleId  INT = (SELECT JobTitleId   FROM v2.Employee WHERE Id = 1);
    DECLARE @StatusId INT = (SELECT StatusId     FROM v2.Employee WHERE Id = 1);

    EXEC tSQLt.AssertEquals 10, @DeptId,   'DepartmentId should be 10 (Engineering)';
    EXEC tSQLt.AssertEquals 20, @TitleId,  'JobTitleId should be 20 (Software Engineer)';
    EXEC tSQLt.AssertEquals 1,  @StatusId, 'StatusId should be 1 (Active)';
END;
GO

-- TEST 2: manager chain — direct report gets correct ManagerId after two-pass insert
CREATE OR ALTER PROCEDURE [MigrateEmployeesTests].[test_migrates_manager_chain]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Employee';
    EXEC tSQLt.FakeTable 'v2.EmployeePhone';
    EXEC tSQLt.FakeTable 'v2.Department';
    EXEC tSQLt.FakeTable 'v2.JobTitle';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v2.Department     (Id, Name)       VALUES (10, 'Engineering');
    INSERT INTO v2.JobTitle       (Id, Title)      VALUES (20, 'Manager'), (21, 'Engineer');
    INSERT INTO v2.EmployeeStatus (Id, StatusName)  VALUES (1,  'Active'), (4, 'Unknown');
    INSERT INTO stg.DepartmentMap VALUES ('Engineering', 10);
    INSERT INTO stg.JobTitleMap   VALUES ('Manager', 20), ('Engineer', 21);
    INSERT INTO stg.StatusMap     VALUES ('Active', 1);

    INSERT INTO v1.Employee (Id, FirstName, LastName, DepartmentName, JobTitle,
                              HireDate, AnnualSalary, Status, ManagerId)
    VALUES (1, 'Alice', 'Smith', 'Engineering', 'Manager',  '2018-01-01', 100000, 'Active', NULL),
           (2, 'Bob',   'Jones', 'Engineering', 'Engineer', '2020-01-01',  80000, 'Active', 1);

    EXEC etl.usp_MigrateEmployees;

    DECLARE @ManagerId INT = (SELECT ManagerId FROM v2.Employee WHERE Id = 2);
    EXEC tSQLt.AssertEquals 1, @ManagerId, 'Bob should reference Alice (Id=1) as manager';
END;
GO

-- TEST 3: employee with valid staged phone → v2.EmployeePhone row created
CREATE OR ALTER PROCEDURE [MigrateEmployeesTests].[test_employee_with_valid_phone_gets_phone_record]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Employee';
    EXEC tSQLt.FakeTable 'v2.EmployeePhone';
    EXEC tSQLt.FakeTable 'v2.Department';
    EXEC tSQLt.FakeTable 'v2.JobTitle';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v2.Department     (Id, Name)      VALUES (10, 'Engineering');
    INSERT INTO v2.JobTitle       (Id, Title)     VALUES (20, 'Engineer');
    INSERT INTO v2.EmployeeStatus (Id, StatusName) VALUES (1,  'Active'), (4, 'Unknown');
    INSERT INTO stg.DepartmentMap VALUES ('Engineering', 10);
    INSERT INTO stg.JobTitleMap   VALUES ('Engineer', 20);
    INSERT INTO stg.StatusMap     VALUES ('Active', 1);

    INSERT INTO v1.Employee (Id, FirstName, LastName, DepartmentName, JobTitle,
                              HireDate, AnnualSalary, Status)
    VALUES (1, 'Eve', 'Davis', 'Engineering', 'Engineer', '2020-01-01', 80000, 'Active');

    -- Pre-staged valid phone (would be created by usp_StagePhoneNumbers in a full run)
    INSERT INTO stg.PhoneStaging (EmployeeId, RawPhone, ParsedDigits, Extension, PhoneTypeId, IsValid)
    VALUES (1, '5125550500', '5125550500', NULL, 1, 1);

    EXEC etl.usp_MigrateEmployees;

    DECLARE @PhoneCount INT = (SELECT COUNT(*) FROM v2.EmployeePhone WHERE EmployeeId = 1);
    DECLARE @PhoneNum VARCHAR(20) = (SELECT PhoneNumber FROM v2.EmployeePhone WHERE EmployeeId = 1);
    EXEC tSQLt.AssertEquals 1,            @PhoneCount, 'Should have 1 phone record';
    EXEC tSQLt.AssertEquals '5125550500', @PhoneNum;
END;
GO

-- TEST 4: employee with NULL phone (nothing in staging) → no v2.EmployeePhone row
CREATE OR ALTER PROCEDURE [MigrateEmployeesTests].[test_employee_with_no_phone_has_no_phone_record]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Employee';
    EXEC tSQLt.FakeTable 'v2.EmployeePhone';
    EXEC tSQLt.FakeTable 'v2.Department';
    EXEC tSQLt.FakeTable 'v2.JobTitle';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v2.Department     (Id, Name)      VALUES (10, 'Engineering');
    INSERT INTO v2.JobTitle       (Id, Title)     VALUES (20, 'Engineer');
    INSERT INTO v2.EmployeeStatus (Id, StatusName) VALUES (1,  'Active'), (4, 'Unknown');
    INSERT INTO stg.DepartmentMap VALUES ('Engineering', 10);
    INSERT INTO stg.JobTitleMap   VALUES ('Engineer', 20);
    INSERT INTO stg.StatusMap     VALUES ('Active', 1);

    INSERT INTO v1.Employee (Id, FirstName, LastName, DepartmentName, JobTitle,
                              HireDate, AnnualSalary, Status, Phone)
    VALUES (1, 'Olivia', 'Martin', 'Engineering', 'Engineer', '2023-06-01', 75000, 'Active', NULL);
    -- stg.PhoneStaging intentionally empty

    EXEC etl.usp_MigrateEmployees;

    DECLARE @PhoneCount INT = (SELECT COUNT(*) FROM v2.EmployeePhone WHERE EmployeeId = 1);
    EXEC tSQLt.AssertEquals 0, @PhoneCount, 'No phone record should exist for employee with NULL phone';
END;
GO
