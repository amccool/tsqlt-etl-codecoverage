USE HRMigration;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'v1')
    EXEC('CREATE SCHEMA v1');
GO

CREATE TABLE v1.Employee (
    Id              INT             NOT NULL CONSTRAINT PK_v1_Employee PRIMARY KEY,
    FirstName       VARCHAR(100)    NOT NULL,
    LastName        VARCHAR(100)    NOT NULL,
    DepartmentName  VARCHAR(100)    NULL,           -- free text, no FK
    JobTitle        VARCHAR(100)    NULL,            -- free text, no FK
    HireDate        DATE            NOT NULL,
    TerminationDate DATE            NULL,
    Email           VARCHAR(255)    NULL,
    Phone           VARCHAR(30)     NULL,            -- free text e.g. "(512) 555-0100 ext 42"
    ManagerId       INT             NULL
        CONSTRAINT FK_v1_Employee_Manager REFERENCES v1.Employee(Id),
    AnnualSalary    DECIMAL(12,2)   NOT NULL CONSTRAINT DF_v1_Employee_Salary DEFAULT 0,
    Status          VARCHAR(20)     NOT NULL CONSTRAINT DF_v1_Employee_Status DEFAULT 'Active'
);

CREATE TABLE v1.Payroll (
    Id              INT             NOT NULL CONSTRAINT PK_v1_Payroll PRIMARY KEY,
    EmployeeId      INT             NOT NULL
        CONSTRAINT FK_v1_Payroll_Employee REFERENCES v1.Employee(Id),
    PeriodStart     DATE            NOT NULL,
    PeriodEnd       DATE            NOT NULL,
    GrossPay        DECIMAL(12,2)   NOT NULL,
    Deductions      DECIMAL(12,2)   NOT NULL CONSTRAINT DF_v1_Payroll_Ded DEFAULT 0,
    NetPay          DECIMAL(12,2)   NOT NULL,
    ProcessedDate   DATE            NOT NULL
);
