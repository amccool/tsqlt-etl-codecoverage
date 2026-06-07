USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'StagePhoneNumbersTests';
GO

-- TEST 1: standard US format "(512) 555-0100" → 10 digits, no extension, IsValid=1
CREATE OR ALTER PROCEDURE [StagePhoneNumbersTests].[test_parses_standard_us_format]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v1.Employee (Id, Phone, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, '(512) 555-0100', 'Alice', 'Smith', '2020-01-01', 80000, 'Active');

    EXEC etl.usp_StagePhoneNumbers;

    DECLARE @Digits VARCHAR(20) = (SELECT ParsedDigits FROM stg.PhoneStaging WHERE EmployeeId = 1);
    DECLARE @Valid  BIT         = (SELECT IsValid       FROM stg.PhoneStaging WHERE EmployeeId = 1);
    DECLARE @Ext    VARCHAR(10) = (SELECT Extension     FROM stg.PhoneStaging WHERE EmployeeId = 1);

    EXEC tSQLt.AssertEquals '5125550100', @Digits;
    EXEC tSQLt.AssertEquals 1,            @Valid;
    EXEC tSQLt.AssertEquals NULL,         @Ext;
END;
GO

-- TEST 2: dotted format "512.555.0101" → 10 digits
CREATE OR ALTER PROCEDURE [StagePhoneNumbersTests].[test_parses_dotted_format]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v1.Employee (Id, Phone, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, '512.555.0101', 'Bob', 'Jones', '2020-01-01', 80000, 'Active');

    EXEC etl.usp_StagePhoneNumbers;

    DECLARE @Digits VARCHAR(20) = (SELECT ParsedDigits FROM stg.PhoneStaging WHERE EmployeeId = 1);
    EXEC tSQLt.AssertEquals '5125550101', @Digits;
END;
GO

-- TEST 3: "(512) 555-0102 ext 42" → digits "5125550102", extension "42", IsValid=1
CREATE OR ALTER PROCEDURE [StagePhoneNumbersTests].[test_parses_phone_with_extension]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v1.Employee (Id, Phone, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, '(512) 555-0102 ext 42', 'Carol', 'Davis', '2020-01-01', 80000, 'Active');

    EXEC etl.usp_StagePhoneNumbers;

    DECLARE @Digits VARCHAR(20) = (SELECT ParsedDigits FROM stg.PhoneStaging WHERE EmployeeId = 1);
    DECLARE @Ext    VARCHAR(10) = (SELECT Extension     FROM stg.PhoneStaging WHERE EmployeeId = 1);
    DECLARE @Valid  BIT         = (SELECT IsValid        FROM stg.PhoneStaging WHERE EmployeeId = 1);

    EXEC tSQLt.AssertEquals '5125550102', @Digits;
    EXEC tSQLt.AssertEquals '42',         @Ext;
    EXEC tSQLt.AssertEquals 1,            @Valid;
END;
GO

-- TEST 4: non-numeric garbage text → IsValid=0
CREATE OR ALTER PROCEDURE [StagePhoneNumbersTests].[test_marks_non_numeric_phone_invalid]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v1.Employee (Id, Phone, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, 'call the office', 'Karen', 'Thomas', '2020-01-01', 75000, 'Active');

    EXEC etl.usp_StagePhoneNumbers;

    DECLARE @Valid BIT = (SELECT IsValid FROM stg.PhoneStaging WHERE EmployeeId = 1);
    EXEC tSQLt.AssertEquals 0, @Valid, 'Garbage phone text should be marked invalid';
END;
GO

-- TEST 5: NULL phone → no staging row at all
CREATE OR ALTER PROCEDURE [StagePhoneNumbersTests].[test_skips_null_phone]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v1.Employee (Id, Phone, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, NULL, 'Olivia', 'Martin', '2023-06-01', 75000, 'Active');

    EXEC etl.usp_StagePhoneNumbers;

    DECLARE @Count INT = (SELECT COUNT(*) FROM stg.PhoneStaging);
    EXEC tSQLt.AssertEquals 0, @Count, 'NULL phone should produce no staging row';
END;
GO

-- TEST 6: international format "+1-512-555-0700" → 11 digits, IsValid=1
CREATE OR ALTER PROCEDURE [StagePhoneNumbersTests].[test_parses_international_format]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v1.Employee (Id, Phone, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, '+1-512-555-0700', 'Grace', 'Wilson', '2021-01-01', 88000, 'Terminated');

    EXEC etl.usp_StagePhoneNumbers;

    DECLARE @Digits VARCHAR(20) = (SELECT ParsedDigits FROM stg.PhoneStaging WHERE EmployeeId = 1);
    DECLARE @Valid  BIT         = (SELECT IsValid       FROM stg.PhoneStaging WHERE EmployeeId = 1);

    EXEC tSQLt.AssertEquals '15125550700', @Digits;
    EXEC tSQLt.AssertEquals 1,             @Valid;
END;
GO
