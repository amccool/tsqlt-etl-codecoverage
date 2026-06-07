USE HRMigration;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'v2')
    EXEC('CREATE SCHEMA v2');
GO

-- Lookup tables: seeded with fixed reference data, not migrated from v1
CREATE TABLE v2.EmployeeStatus (
    Id          INT         NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_EmployeeStatus PRIMARY KEY,
    StatusName  VARCHAR(50) NOT NULL CONSTRAINT UQ_v2_EmployeeStatus_Name UNIQUE
);

CREATE TABLE v2.PhoneType (
    Id          INT         NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_PhoneType PRIMARY KEY,
    TypeName    VARCHAR(50) NOT NULL CONSTRAINT UQ_v2_PhoneType_Name UNIQUE
);

-- Dimension tables: populated by migration from v1 free-text columns
CREATE TABLE v2.Department (
    Id          INT          NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_Department PRIMARY KEY,
    Name        VARCHAR(100) NOT NULL CONSTRAINT UQ_v2_Department_Name UNIQUE,
    CostCenter  VARCHAR(20)  NULL
);

CREATE TABLE v2.JobTitle (
    Id      INT          NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_JobTitle PRIMARY KEY,
    Title   VARCHAR(100) NOT NULL CONSTRAINT UQ_v2_JobTitle_Title UNIQUE
);

-- Core employee fact table: replaces flat v1.Employee with proper FKs
CREATE TABLE v2.Employee (
    Id              INT             NOT NULL CONSTRAINT PK_v2_Employee PRIMARY KEY,
    FirstName       VARCHAR(100)    NOT NULL,
    LastName        VARCHAR(100)    NOT NULL,
    DepartmentId    INT             NOT NULL CONSTRAINT FK_v2_Employee_Dept   REFERENCES v2.Department(Id),
    JobTitleId      INT             NOT NULL CONSTRAINT FK_v2_Employee_Title  REFERENCES v2.JobTitle(Id),
    HireDate        DATE            NOT NULL,
    TerminationDate DATE            NULL,
    Email           VARCHAR(255)    NULL,
    ManagerId       INT             NULL CONSTRAINT FK_v2_Employee_Manager REFERENCES v2.Employee(Id),
    StatusId        INT             NOT NULL CONSTRAINT FK_v2_Employee_Status REFERENCES v2.EmployeeStatus(Id),
    AnnualSalary    DECIMAL(12,2)   NOT NULL CONSTRAINT DF_v2_Employee_Salary DEFAULT 0
);

-- Normalised phone numbers: replaces the free-text Phone VARCHAR(30) in v1
CREATE TABLE v2.EmployeePhone (
    Id          INT          NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_EmployeePhone PRIMARY KEY,
    EmployeeId  INT          NOT NULL CONSTRAINT FK_v2_Phone_Employee REFERENCES v2.Employee(Id),
    PhoneTypeId INT          NOT NULL CONSTRAINT FK_v2_Phone_Type     REFERENCES v2.PhoneType(Id),
    PhoneNumber VARCHAR(20)  NOT NULL,
    Extension   VARCHAR(10)  NULL
);

CREATE TABLE v2.Payroll (
    Id              INT             NOT NULL CONSTRAINT PK_v2_Payroll PRIMARY KEY,
    EmployeeId      INT             NOT NULL CONSTRAINT FK_v2_Payroll_Employee REFERENCES v2.Employee(Id),
    PeriodStart     DATE            NOT NULL,
    PeriodEnd       DATE            NOT NULL,
    GrossPay        DECIMAL(12,2)   NOT NULL,
    Deductions      DECIMAL(12,2)   NOT NULL CONSTRAINT DF_v2_Payroll_Ded DEFAULT 0,
    NetPay          DECIMAL(12,2)   NOT NULL,
    ProcessedDate   DATE            NOT NULL
);
