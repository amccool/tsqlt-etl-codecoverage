# HR/Payroll v1→v2 Migration — tSQLt POC Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a fully-Dockerised SQL Server POC that demonstrates ELT transforms from a flat HR/payroll v1 schema to a normalised v2 schema, with tSQLt unit tests and SonarCloud-compatible coverage/test-result XML.

**Architecture:** Single SQL Server database (`HRMigration`) with schemas `v1` (source), `v2` (target), `stg` (staging/maps), and `etl` (transform stored procedures). tSQLt test classes live in the same database. A PowerShell script converts tSQLt XML to JUnit + Generic Coverage XML for SonarCloud.

**Tech Stack:** SQL Server 2022 (Docker), tSQLt v1.0.8083.3529, sqlcmd, PowerShell 7, Docker Compose

---

## File Map

```
tSQLt-poc/
├── docker-compose.yml
├── .env.example
├── .gitignore
├── sonar-project.properties
├── docker/
│   └── Dockerfile.init
├── sql/
│   ├── 00_bootstrap.sql
│   ├── v1/
│   │   ├── 01_schema.sql
│   │   └── 02_sample_data.sql
│   ├── v2/
│   │   ├── 01_schema.sql
│   │   └── 02_seed_data.sql
│   ├── stg/
│   │   └── 01_staging_tables.sql
│   └── etl/
│       ├── 00_schema.sql
│       ├── usp_StageDepartments.sql
│       ├── usp_StageJobTitles.sql
│       ├── usp_StageEmployeeStatus.sql
│       ├── usp_StagePhoneNumbers.sql
│       ├── usp_MigrateEmployees.sql
│       ├── usp_MigratePayroll.sql
│       └── usp_RunFullMigration.sql
├── tests/
│   ├── 00_install_tsqlt.sql
│   ├── StageDepartmentsTests.sql
│   ├── StageJobTitlesTests.sql
│   ├── StageEmployeeStatusTests.sql
│   ├── StagePhoneNumbersTests.sql
│   ├── MigrateEmployeesTests.sql
│   ├── MigratePayrollTests.sql
│   └── 99_run_all_tests.sql
├── scripts/
│   ├── init-db.sh
│   ├── run-tests.sh
│   └── convert-results.ps1
└── reports/          ← gitignored, bind-mounted in Docker
```

---

## Task 1: Project Scaffolding

**Files:**
- Create: `.gitignore`
- Create: `.env.example`
- Create: `reports/.gitkeep`

- [ ] **Step 1: Create .gitignore**

```
reports/
*.xml
!reports/.gitkeep
.env
```

- [ ] **Step 2: Create .env.example**

```
SA_PASSWORD=YourStr0ngP@ssword!
SQL_SERVER=sqlserver
```

- [ ] **Step 3: Create reports placeholder**

```bash
mkdir reports
touch reports/.gitkeep
```

- [ ] **Step 4: Commit**

```bash
git init
git add .gitignore .env.example reports/.gitkeep
git commit -m "chore: project scaffolding"
```

---

## Task 2: Docker Compose + Init Dockerfile

**Files:**
- Create: `docker-compose.yml`
- Create: `docker/Dockerfile.init`

- [ ] **Step 1: Create docker-compose.yml**

```yaml
version: '3.8'

services:
  sqlserver:
    image: mcr.microsoft.com/mssql/server:2022-latest
    environment:
      SA_PASSWORD: ${SA_PASSWORD}
      ACCEPT_EULA: Y
      MSSQL_PID: Developer
    ports:
      - "1433:1433"
    healthcheck:
      test: /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$$SA_PASSWORD" -Q "SELECT 1" -No
      interval: 10s
      timeout: 5s
      retries: 12
      start_period: 30s

  db-init:
    build:
      context: .
      dockerfile: docker/Dockerfile.init
    depends_on:
      sqlserver:
        condition: service_healthy
    environment:
      SA_PASSWORD: ${SA_PASSWORD}
      SQL_SERVER: sqlserver
    volumes:
      - ./sql:/sql:ro
      - ./tests:/tests:ro
      - ./scripts:/scripts:ro
      - ./reports:/reports
    command: ["/bin/bash", "/scripts/init-db.sh"]

  test-runner:
    build:
      context: .
      dockerfile: docker/Dockerfile.init
    depends_on:
      db-init:
        condition: service_completed_successfully
    environment:
      SA_PASSWORD: ${SA_PASSWORD}
      SQL_SERVER: sqlserver
    volumes:
      - ./tests:/tests:ro
      - ./scripts:/scripts:ro
      - ./reports:/reports
    command: ["/bin/bash", "/scripts/run-tests.sh"]

  report-gen:
    image: mcr.microsoft.com/powershell:latest
    depends_on:
      test-runner:
        condition: service_completed_successfully
    volumes:
      - ./scripts:/scripts:ro
      - ./reports:/reports
    command: ["pwsh", "/scripts/convert-results.ps1"]
```

- [ ] **Step 2: Create docker/Dockerfile.init**

```dockerfile
FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y curl apt-transport-https gnupg2 wget unzip

# Install mssql-tools18 (provides sqlcmd)
RUN curl -sSL https://packages.microsoft.com/keys/microsoft.asc | apt-key add - \
 && curl -sSL https://packages.microsoft.com/config/ubuntu/22.04/prod.list \
    > /etc/apt/sources.list.d/msprod.list \
 && apt-get update \
 && ACCEPT_EULA=Y apt-get install -y mssql-tools18 unixodbc-dev

ENV PATH="$PATH:/opt/mssql-tools18/bin"
```

- [ ] **Step 3: Copy .env.example to .env and set a password**

```bash
cp .env.example .env
# Edit .env and set SA_PASSWORD to something 8+ chars with uppercase, lowercase, digit, symbol
```

- [ ] **Step 4: Verify Docker builds**

```bash
docker compose build db-init
```
Expected: Build completes with no errors.

- [ ] **Step 5: Commit**

```bash
git add docker-compose.yml docker/Dockerfile.init
git commit -m "feat: add Docker Compose and init Dockerfile"
```

---

## Task 3: SQL Bootstrap

**Files:**
- Create: `sql/00_bootstrap.sql`

- [ ] **Step 1: Create sql/00_bootstrap.sql**

```sql
-- Enable CLR (required by tSQLt)
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
EXEC sp_configure 'clr enabled', 1;
RECONFIGURE;
-- Disable CLR strict security so unsigned assemblies (tSQLt) can load
EXEC sp_configure 'clr strict security', 0;
RECONFIGURE;

-- Create database
IF DB_ID('HRMigration') IS NULL
    CREATE DATABASE HRMigration;
GO

ALTER DATABASE HRMigration SET TRUSTWORTHY ON;
GO

USE HRMigration;
GO
```

- [ ] **Step 2: Commit**

```bash
git add sql/00_bootstrap.sql
git commit -m "feat: add SQL bootstrap (CLR enable, DB create)"
```

---

## Task 4: v1 Schema

**Files:**
- Create: `sql/v1/01_schema.sql`

- [ ] **Step 1: Create sql/v1/01_schema.sql**

```sql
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
```

- [ ] **Step 2: Commit**

```bash
git add sql/v1/01_schema.sql
git commit -m "feat: add v1 flat HR schema"
```

---

## Task 5: v1 Sample Data

**Files:**
- Create: `sql/v1/02_sample_data.sql`

Note: employees 1–4 are directors (no manager). Employees 5–15 report to them. Employee 14 has a deliberately messy DepartmentName (extra spaces) and lowercase status to exercise trim/normalisation logic. Employee 11 has a non-parseable phone. Employee 15 has no phone.

- [ ] **Step 1: Create sql/v1/02_sample_data.sql**

```sql
USE HRMigration;
GO

SET IDENTITY_INSERT v1.Employee OFF;

INSERT INTO v1.Employee
    (Id, FirstName, LastName, DepartmentName, JobTitle,
     HireDate, TerminationDate, Email, Phone, ManagerId, AnnualSalary, Status)
VALUES
-- Directors (no manager)
(1,  'Alice',   'Smith',    'Engineering', 'VP of Engineering',      '2015-03-01', NULL,         'alice.smith@hrpoc.com',    '(512) 555-0100',          NULL, 140000.00, 'Active'),
(2,  'Bob',     'Johnson',  'HR',          'HR Director',            '2016-07-15', NULL,         'bob.johnson@hrpoc.com',    '512.555.0200',             NULL, 120000.00, 'Active'),
(3,  'Carol',   'Williams', 'Finance',     'Finance Director',       '2014-11-01', NULL,         'carol.williams@hrpoc.com', '(512) 555-0300 ext 12',    NULL, 130000.00, 'Active'),
(4,  'David',   'Brown',    'Marketing',   'Marketing Director',     '2017-05-20', NULL,         'david.brown@hrpoc.com',    NULL,                       NULL, 115000.00, 'Active'),
-- Engineering team (ManagerId = 1)
(5,  'Eve',     'Davis',    'Engineering', 'Senior Software Engineer','2018-02-14', NULL,         'eve.davis@hrpoc.com',      '5125550500',               1,    110000.00, 'Active'),
(6,  'Frank',   'Miller',   'Engineering', 'Software Engineer',      '2020-06-01', NULL,         'frank.miller@hrpoc.com',   '(512) 555-0600 ext 6',     1,     90000.00, 'Active'),
(7,  'Grace',   'Wilson',   'Engineering', 'Software Engineer',      '2021-09-13', '2023-04-30', 'grace.wilson@hrpoc.com',   '+1-512-555-0700',          1,     88000.00, 'Terminated'),
-- HR team (ManagerId = 2)
(8,  'Henry',   'Moore',    'HR',          'HR Generalist',          '2019-03-01', NULL,         'henry.moore@hrpoc.com',    '512-555-0800',             2,     72000.00, 'Active'),
(9,  'Iris',    'Taylor',   'HR',          'Recruiter',              '2021-01-15', NULL,         'iris.taylor@hrpoc.com',    '(512) 555-0900',           2,     68000.00, 'On Leave'),
-- Finance team (ManagerId = 3)
(10, 'Jack',    'Anderson', 'Finance',     'Senior Accountant',      '2017-08-01', NULL,         'jack.anderson@hrpoc.com',  '(512) 555-1000 ext 10',    3,     95000.00, 'Active'),
(11, 'Karen',   'Thomas',   'Finance',     'Accountant',             '2022-03-15', NULL,         'karen.thomas@hrpoc.com',   'call the office',          3,     75000.00, 'Active'),
-- Marketing team (ManagerId = 4)
(12, 'Leo',     'Jackson',  'Marketing',   'Marketing Manager',      '2018-11-01', NULL,         'leo.jackson@hrpoc.com',    '5125551200',               4,    100000.00, 'Active'),
(13, 'Maria',   'White',    'Marketing',   'Marketing Analyst',      '2022-07-01', NULL,         'maria.white@hrpoc.com',    '(512) 555-1300',           4,     72000.00, 'Active'),
-- Messy data rows
(14, 'Nathan',  'Harris',   '  Engineering  ', 'Software Engineer',  '2023-01-09', NULL,         'nathan.harris@hrpoc.com',  '512.555.1400',             1,     85000.00, 'active'),   -- lowercase status, padded dept
(15, 'Olivia',  'Martin',   'Engineering', 'Junior Software Engineer','2023-06-01', NULL,         'olivia.martin@hrpoc.com',  NULL,                       5,     75000.00, 'Active');  -- no phone

-- Payroll: 2 periods for active non-director employees (IDs 5,6,8,9,10,11,12,13,14,15)
INSERT INTO v1.Payroll
    (Id, EmployeeId, PeriodStart, PeriodEnd, GrossPay, Deductions, NetPay, ProcessedDate)
VALUES
(1,  5,  '2024-01-01','2024-01-15', 4230.77, 1057.69, 3173.08, '2024-01-16'),
(2,  5,  '2024-01-16','2024-01-31', 4230.77, 1057.69, 3173.08, '2024-02-01'),
(3,  6,  '2024-01-01','2024-01-15', 3461.54,  865.39, 2596.15, '2024-01-16'),
(4,  6,  '2024-01-16','2024-01-31', 3461.54,  865.39, 2596.15, '2024-02-01'),
(5,  8,  '2024-01-01','2024-01-15', 2769.23,  692.31, 2076.92, '2024-01-16'),
(6,  8,  '2024-01-16','2024-01-31', 2769.23,  692.31, 2076.92, '2024-02-01'),
(7,  9,  '2024-01-01','2024-01-15', 2615.38,  653.85, 1961.54, '2024-01-16'),
(8,  9,  '2024-01-16','2024-01-31', 2615.38,  653.85, 1961.54, '2024-02-01'),
(9,  10, '2024-01-01','2024-01-15', 3653.85,  913.46, 2740.38, '2024-01-16'),
(10, 10, '2024-01-16','2024-01-31', 3653.85,  913.46, 2740.38, '2024-02-01'),
(11, 11, '2024-01-01','2024-01-15', 2884.62,  721.15, 2163.46, '2024-01-16'),
(12, 11, '2024-01-16','2024-01-31', 2884.62,  721.15, 2163.46, '2024-02-01'),
(13, 12, '2024-01-01','2024-01-15', 3846.15,  961.54, 2884.62, '2024-01-16'),
(14, 12, '2024-01-16','2024-01-31', 3846.15,  961.54, 2884.62, '2024-02-01'),
(15, 13, '2024-01-01','2024-01-15', 2769.23,  692.31, 2076.92, '2024-01-16'),
(16, 13, '2024-01-16','2024-01-31', 2769.23,  692.31, 2076.92, '2024-02-01'),
(17, 14, '2024-01-01','2024-01-15', 3269.23,  817.31, 2451.92, '2024-01-16'),
(18, 14, '2024-01-16','2024-01-31', 3269.23,  817.31, 2451.92, '2024-02-01'),
(19, 15, '2024-01-01','2024-01-15', 2884.62,  721.15, 2163.46, '2024-01-16'),
(20, 15, '2024-01-16','2024-01-31', 2884.62,  721.15, 2163.46, '2024-02-01');
```

- [ ] **Step 2: Commit**

```bash
git add sql/v1/02_sample_data.sql
git commit -m "feat: add v1 sample data (15 employees, 20 payroll rows)"
```

---

## Task 6: v2 Schema

**Files:**
- Create: `sql/v2/01_schema.sql`

- [ ] **Step 1: Create sql/v2/01_schema.sql**

```sql
USE HRMigration;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'v2')
    EXEC('CREATE SCHEMA v2');
GO

-- Lookup tables (seeded with reference data, never migrated from v1)
CREATE TABLE v2.EmployeeStatus (
    Id          INT         NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_EmployeeStatus PRIMARY KEY,
    StatusName  VARCHAR(50) NOT NULL CONSTRAINT UQ_v2_EmployeeStatus_Name UNIQUE
);

CREATE TABLE v2.PhoneType (
    Id          INT         NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_PhoneType PRIMARY KEY,
    TypeName    VARCHAR(50) NOT NULL CONSTRAINT UQ_v2_PhoneType_Name UNIQUE
);

-- Dimension tables (populated by migration from v1)
CREATE TABLE v2.Department (
    Id          INT          NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_Department PRIMARY KEY,
    Name        VARCHAR(100) NOT NULL CONSTRAINT UQ_v2_Department_Name UNIQUE,
    CostCenter  VARCHAR(20)  NULL
);

CREATE TABLE v2.JobTitle (
    Id      INT          NOT NULL IDENTITY(1,1) CONSTRAINT PK_v2_JobTitle PRIMARY KEY,
    Title   VARCHAR(100) NOT NULL CONSTRAINT UQ_v2_JobTitle_Title UNIQUE
);

-- Core employee fact table
CREATE TABLE v2.Employee (
    Id              INT             NOT NULL CONSTRAINT PK_v2_Employee PRIMARY KEY,
    FirstName       VARCHAR(100)    NOT NULL,
    LastName        VARCHAR(100)    NOT NULL,
    DepartmentId    INT             NOT NULL CONSTRAINT FK_v2_Employee_Dept    REFERENCES v2.Department(Id),
    JobTitleId      INT             NOT NULL CONSTRAINT FK_v2_Employee_Title   REFERENCES v2.JobTitle(Id),
    HireDate        DATE            NOT NULL,
    TerminationDate DATE            NULL,
    Email           VARCHAR(255)    NULL,
    ManagerId       INT             NULL CONSTRAINT FK_v2_Employee_Manager REFERENCES v2.Employee(Id),
    StatusId        INT             NOT NULL CONSTRAINT FK_v2_Employee_Status  REFERENCES v2.EmployeeStatus(Id),
    AnnualSalary    DECIMAL(12,2)   NOT NULL CONSTRAINT DF_v2_Employee_Salary DEFAULT 0
);

-- Normalised phone numbers (replaces the free-text Phone column in v1)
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
```

- [ ] **Step 2: Commit**

```bash
git add sql/v2/01_schema.sql
git commit -m "feat: add v2 normalised HR schema"
```

---

## Task 7: v2 Seed Data

**Files:**
- Create: `sql/v2/02_seed_data.sql`

- [ ] **Step 1: Create sql/v2/02_seed_data.sql**

```sql
USE HRMigration;
GO

-- EmployeeStatus: fixed reference values; v1 free-text gets mapped to these
SET IDENTITY_INSERT v2.EmployeeStatus ON;
INSERT INTO v2.EmployeeStatus (Id, StatusName) VALUES
    (1, 'Active'),
    (2, 'Terminated'),
    (3, 'On Leave'),
    (4, 'Unknown');
SET IDENTITY_INSERT v2.EmployeeStatus OFF;

-- PhoneType: all v1 phones default to Work type during migration
SET IDENTITY_INSERT v2.PhoneType ON;
INSERT INTO v2.PhoneType (Id, TypeName) VALUES
    (1, 'Work'),
    (2, 'Mobile'),
    (3, 'Home');
SET IDENTITY_INSERT v2.PhoneType OFF;
```

- [ ] **Step 2: Commit**

```bash
git add sql/v2/02_seed_data.sql
git commit -m "feat: add v2 reference data seed (EmployeeStatus, PhoneType)"
```

---

## Task 8: Staging Tables

**Files:**
- Create: `sql/stg/01_staging_tables.sql`

- [ ] **Step 1: Create sql/stg/01_staging_tables.sql**

```sql
USE HRMigration;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'stg')
    EXEC('CREATE SCHEMA stg');
GO

-- Maps v1 free-text DepartmentName → v2.Department.Id
CREATE TABLE stg.DepartmentMap (
    v1Name  VARCHAR(100)    NOT NULL CONSTRAINT PK_stg_DepartmentMap PRIMARY KEY,
    v2Id    INT             NOT NULL
);

-- Maps v1 free-text JobTitle → v2.JobTitle.Id
CREATE TABLE stg.JobTitleMap (
    v1Title VARCHAR(100)    NOT NULL CONSTRAINT PK_stg_JobTitleMap PRIMARY KEY,
    v2Id    INT             NOT NULL
);

-- Maps v1 free-text Status → v2.EmployeeStatus.Id
CREATE TABLE stg.StatusMap (
    v1Status    VARCHAR(20) NOT NULL CONSTRAINT PK_stg_StatusMap PRIMARY KEY,
    v2Id        INT         NOT NULL
);

-- Parsed/validated phone numbers, ready to load into v2.EmployeePhone
CREATE TABLE stg.PhoneStaging (
    EmployeeId      INT             NOT NULL,
    RawPhone        VARCHAR(30)     NULL,
    ParsedDigits    VARCHAR(20)     NULL,
    Extension       VARCHAR(10)     NULL,
    PhoneTypeId     INT             NOT NULL CONSTRAINT DF_stg_Phone_Type DEFAULT 1,
    IsValid         BIT             NOT NULL CONSTRAINT DF_stg_Phone_Valid DEFAULT 0
);
```

- [ ] **Step 2: Commit**

```bash
git add sql/stg/01_staging_tables.sql
git commit -m "feat: add stg schema and staging/mapping tables"
```

---

## Task 9: ETL Schema + tSQLt Installation Script

**Files:**
- Create: `sql/etl/00_schema.sql`
- Create: `tests/00_install_tsqlt.sql`
- Create: `scripts/download-tsqlt.sh`

- [ ] **Step 1: Create sql/etl/00_schema.sql**

```sql
USE HRMigration;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'etl')
    EXEC('CREATE SCHEMA etl');
GO
```

- [ ] **Step 2: Create scripts/download-tsqlt.sh**

```bash
#!/bin/bash
set -e
TSQLT_VERSION="v1.0.8083.3529"
TSQLT_ZIP="/tmp/tSQLt.zip"
TSQLT_DIR="/tmp/tSQLt"

if [ ! -f "/sql/tests/tSQLt.class.sql" ]; then
    echo "Downloading tSQLt ${TSQLT_VERSION}..."
    wget -q "https://github.com/tSQLt-org/tSQLt/releases/download/${TSQLT_VERSION}/tSQLt_${TSQLT_VERSION#v}.zip" \
         -O "${TSQLT_ZIP}"
    mkdir -p "${TSQLT_DIR}"
    unzip -q "${TSQLT_ZIP}" -d "${TSQLT_DIR}"
    cp "${TSQLT_DIR}/tSQLt.class.sql" /reports/tSQLt.class.sql
    echo "tSQLt downloaded."
fi
```

- [ ] **Step 3: Create tests/00_install_tsqlt.sql**

This file is populated at runtime from the downloaded tSQLt.class.sql. The init script handles this. Create a placeholder that documents the intent:

```sql
-- This file is replaced at runtime by scripts/init-db.sh with the downloaded tSQLt.class.sql
-- tSQLt requires: CLR enabled, clr strict security = 0, DB TRUSTWORTHY ON
-- All three are set in sql/00_bootstrap.sql
PRINT 'tSQLt placeholder - replaced by init-db.sh';
```

- [ ] **Step 4: Commit**

```bash
git add sql/etl/00_schema.sql tests/00_install_tsqlt.sql scripts/download-tsqlt.sh
git commit -m "feat: add etl schema and tSQLt download script"
```

---

## Task 10: usp_StageDepartments — TDD

**Files:**
- Create: `tests/StageDepartmentsTests.sql`
- Create: `sql/etl/usp_StageDepartments.sql`

- [ ] **Step 1: Write the failing tests first — tests/StageDepartmentsTests.sql**

```sql
USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'StageDepartmentsTests';
GO

-- TEST 1: deduplication — two employees with same dept → one Department row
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

-- TEST 2: trims leading/trailing whitespace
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
    EXEC tSQLt.AssertEquals 1, @Count, 'Trimmed names that match should produce one row';
END;
GO

-- TEST 3: skips NULL and empty-string department names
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
    EXEC tSQLt.AssertEquals 0, @Count, 'NULL or empty department names should produce no rows';
END;
GO

-- TEST 4: populates stg.DepartmentMap with a mapping entry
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
```

- [ ] **Step 2: Create the ETL schema placeholder so test classes can be loaded (procedure doesn't exist yet)**

Run to confirm tests fail with "could not find stored procedure":
```sql
-- In SSMS or sqlcmd targeting HRMigration:
EXEC tSQLt.Run 'StageDepartmentsTests';
```
Expected: tests fail — `etl.usp_StageDepartments` not found.

- [ ] **Step 3: Implement sql/etl/usp_StageDepartments.sql**

```sql
USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_StageDepartments
AS
BEGIN
    SET NOCOUNT ON;

    -- 1. Insert distinct, trimmed department names that don't already exist in v2
    INSERT INTO v2.Department (Name)
    SELECT DISTINCT LTRIM(RTRIM(DepartmentName))
    FROM v1.Employee
    WHERE DepartmentName IS NOT NULL
      AND LTRIM(RTRIM(DepartmentName)) <> ''
      AND LTRIM(RTRIM(DepartmentName)) NOT IN (SELECT Name FROM v2.Department);

    -- 2. Rebuild the mapping table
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
```

- [ ] **Step 4: Run the tests — expect all 4 to pass**

```bash
# Run via sqlcmd (adjust SA_PASSWORD)
sqlcmd -S localhost,1433 -U sa -P "$SA_PASSWORD" -d HRMigration \
  -Q "EXEC tSQLt.Run 'StageDepartmentsTests';"
```
Expected output: 4 tests, 0 failures.

- [ ] **Step 5: Commit**

```bash
git add tests/StageDepartmentsTests.sql sql/etl/usp_StageDepartments.sql
git commit -m "feat: usp_StageDepartments with 4 tSQLt tests (TDD)"
```

---

## Task 11: usp_StageJobTitles — TDD

**Files:**
- Create: `tests/StageJobTitlesTests.sql`
- Create: `sql/etl/usp_StageJobTitles.sql`

- [ ] **Step 1: Write tests — tests/StageJobTitlesTests.sql**

```sql
USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'StageJobTitlesTests';
GO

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
    EXEC tSQLt.AssertEquals 1, @MapCount, 'Should have a mapping entry for Accountant';
END;
GO
```

- [ ] **Step 2: Implement sql/etl/usp_StageJobTitles.sql**

```sql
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
```

- [ ] **Step 3: Run the tests**

```bash
sqlcmd -S localhost,1433 -U sa -P "$SA_PASSWORD" -d HRMigration \
  -Q "EXEC tSQLt.Run 'StageJobTitlesTests';"
```
Expected: 3 tests, 0 failures.

- [ ] **Step 4: Commit**

```bash
git add tests/StageJobTitlesTests.sql sql/etl/usp_StageJobTitles.sql
git commit -m "feat: usp_StageJobTitles with 3 tSQLt tests (TDD)"
```

---

## Task 12: usp_StageEmployeeStatus — TDD

**Files:**
- Create: `tests/StageEmployeeStatusTests.sql`
- Create: `sql/etl/usp_StageEmployeeStatus.sql`

- [ ] **Step 1: Write tests — tests/StageEmployeeStatusTests.sql**

```sql
USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'StageEmployeeStatusTests';
GO

-- TEST 1: exact match maps to correct v2 status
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

-- TEST 2: unrecognised status maps to Unknown (id 4)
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
    EXEC tSQLt.AssertEquals 4, @MappedId, 'Unknown status should fall back to id 4 (Unknown)';
END;
GO

-- TEST 3: case-insensitive — lowercase 'active' maps to Active (id 1)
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
    EXEC tSQLt.AssertEquals 1, @MappedId, 'Lowercase active should still map to id 1';
END;
GO
```

- [ ] **Step 2: Implement sql/etl/usp_StageEmployeeStatus.sql**

```sql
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
            -- Case-insensitive match on StatusName
            (SELECT Id FROM v2.EmployeeStatus
             WHERE StatusName = LTRIM(RTRIM(e.Status)) COLLATE SQL_Latin1_General_CP1_CI_AS),
            -- Fall back to 'Unknown'
            (SELECT Id FROM v2.EmployeeStatus WHERE StatusName = 'Unknown')
        ) AS v2Id
    FROM v1.Employee e
    WHERE e.Status IS NOT NULL;
END;
GO
```

- [ ] **Step 3: Run the tests**

```bash
sqlcmd -S localhost,1433 -U sa -P "$SA_PASSWORD" -d HRMigration \
  -Q "EXEC tSQLt.Run 'StageEmployeeStatusTests';"
```
Expected: 3 tests, 0 failures.

- [ ] **Step 4: Commit**

```bash
git add tests/StageEmployeeStatusTests.sql sql/etl/usp_StageEmployeeStatus.sql
git commit -m "feat: usp_StageEmployeeStatus with 3 tSQLt tests — case-insensitive, Unknown fallback"
```

---

## Task 13: usp_StagePhoneNumbers — TDD

This is the most interesting transform. It parses free-text phone strings like `(512) 555-0100 ext 42` into digits + extension.

**Files:**
- Create: `tests/StagePhoneNumbersTests.sql`
- Create: `sql/etl/usp_StagePhoneNumbers.sql`

- [ ] **Step 1: Write tests — tests/StagePhoneNumbersTests.sql**

```sql
USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'StagePhoneNumbersTests';
GO

-- TEST 1: standard US format "(512) 555-0100"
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
    EXEC tSQLt.AssertEquals 1, @Valid;
    EXEC tSQLt.AssertEquals NULL, @Ext;
END;
GO

-- TEST 2: dotted format "512.555.0101"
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

-- TEST 3: with extension — "(512) 555-0102 ext 42"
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
    EXEC tSQLt.AssertEquals '42', @Ext;
    EXEC tSQLt.AssertEquals 1, @Valid;
END;
GO

-- TEST 4: non-numeric garbage marks IsValid = 0
CREATE OR ALTER PROCEDURE [StagePhoneNumbersTests].[test_marks_non_numeric_phone_invalid]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v1.Employee (Id, Phone, FirstName, LastName, HireDate, AnnualSalary, Status)
    VALUES (1, 'call the office', 'Karen', 'Thomas', '2020-01-01', 75000, 'Active');

    EXEC etl.usp_StagePhoneNumbers;

    DECLARE @Valid BIT = (SELECT IsValid FROM stg.PhoneStaging WHERE EmployeeId = 1);
    EXEC tSQLt.AssertEquals 0, @Valid, 'Garbage phone text should be invalid';
END;
GO

-- TEST 5: NULL phone — row should not be inserted into staging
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

-- TEST 6: international format "+1-512-555-0700" → 11 digits, IsValid = 1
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
    EXEC tSQLt.AssertEquals 1, @Valid;
END;
GO
```

- [ ] **Step 2: Implement sql/etl/usp_StagePhoneNumbers.sql**

```sql
USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_StagePhoneNumbers
AS
BEGIN
    SET NOCOUNT ON;

    TRUNCATE TABLE stg.PhoneStaging;

    ;WITH PhoneSplit AS (
        -- Separate main number from extension text
        SELECT
            Id,
            Phone AS RawPhone,
            CHARINDEX('ext', LOWER(ISNULL(Phone, ''))) AS ExtPos,
            ISNULL(Phone, '') AS FullPhone
        FROM v1.Employee
        WHERE Phone IS NOT NULL
          AND LTRIM(RTRIM(Phone)) <> ''
    ),
    Separated AS (
        SELECT
            Id,
            RawPhone,
            CASE WHEN ExtPos > 0
                 THEN LEFT(FullPhone, ExtPos - 1)
                 ELSE FullPhone
            END AS MainPart,
            CASE WHEN ExtPos > 0
                 THEN LTRIM(RTRIM(SUBSTRING(FullPhone, ExtPos + 3, 20)))
                 ELSE NULL
            END AS RawExt
        FROM PhoneSplit
    ),
    -- Strip non-digit characters from each part using repeated REPLACE
    Cleaned AS (
        SELECT
            Id,
            RawPhone,
            -- Remove all common non-digit characters from the main phone part
            REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
            REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
            REPLACE(
                MainPart,
                '(',''),')',''),'-',''),'.',''),' ',''),
                '+',''),'/',''),'#',''),',',''),'x',''),
                'X','')                              AS ParsedDigits,
            -- Strip non-digits from extension
            CASE WHEN RawExt IS NOT NULL
                 THEN REPLACE(REPLACE(REPLACE(REPLACE(RawExt,' ',''),'-',''),'.',''),',','')
                 ELSE NULL
            END                                      AS Extension
        FROM Separated
    )
    INSERT INTO stg.PhoneStaging
        (EmployeeId, RawPhone, ParsedDigits, Extension, PhoneTypeId, IsValid)
    SELECT
        Id,
        RawPhone,
        ParsedDigits,
        NULLIF(Extension, ''),
        1, -- Default: Work phone type
        CASE
            WHEN LEN(ParsedDigits) IN (10, 11)
             AND ParsedDigits NOT LIKE '%[^0-9]%'
            THEN 1
            ELSE 0
        END
    FROM Cleaned;
END;
GO
```

- [ ] **Step 3: Run the tests**

```bash
sqlcmd -S localhost,1433 -U sa -P "$SA_PASSWORD" -d HRMigration \
  -Q "EXEC tSQLt.Run 'StagePhoneNumbersTests';"
```
Expected: 6 tests, 0 failures.

- [ ] **Step 4: Commit**

```bash
git add tests/StagePhoneNumbersTests.sql sql/etl/usp_StagePhoneNumbers.sql
git commit -m "feat: usp_StagePhoneNumbers with 6 tSQLt tests — regex-free T-SQL phone parsing"
```

---

## Task 14: usp_MigrateEmployees — TDD

**Files:**
- Create: `tests/MigrateEmployeesTests.sql`
- Create: `sql/etl/usp_MigrateEmployees.sql`

- [ ] **Step 1: Write tests — tests/MigrateEmployeesTests.sql**

```sql
USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'MigrateEmployeesTests';
GO

-- Helper: set up all staging maps and v2 reference data in a test
-- (repeated in each test since tSQLt wraps each in a transaction)

-- TEST 1: employee migrated with correct FK lookups
CREATE OR ALTER PROCEDURE [MigrateEmployeesTests].[test_migrates_employee_with_correct_fk_lookups]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Employee';
    EXEC tSQLt.FakeTable 'v2.EmployeePhone';
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';
    EXEC tSQLt.FakeTable 'v2.Department';
    EXEC tSQLt.FakeTable 'v2.JobTitle';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';

    INSERT INTO v2.Department     (Id, Name)           VALUES (10, 'Engineering');
    INSERT INTO v2.JobTitle       (Id, Title)          VALUES (20, 'Software Engineer');
    INSERT INTO v2.EmployeeStatus (Id, StatusName)     VALUES (1,  'Active'), (4, 'Unknown');
    INSERT INTO stg.DepartmentMap (v1Name, v2Id)       VALUES ('Engineering', 10);
    INSERT INTO stg.JobTitleMap   (v1Title, v2Id)      VALUES ('Software Engineer', 20);
    INSERT INTO stg.StatusMap     (v1Status, v2Id)     VALUES ('Active', 1);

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

-- TEST 2: manager chain — ManagerId is wired after all employees inserted
CREATE OR ALTER PROCEDURE [MigrateEmployeesTests].[test_migrates_manager_chain]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Employee';
    EXEC tSQLt.FakeTable 'v2.EmployeePhone';
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';
    EXEC tSQLt.FakeTable 'v2.Department';
    EXEC tSQLt.FakeTable 'v2.JobTitle';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';

    INSERT INTO v2.Department     (Id, Name)       VALUES (10, 'Engineering');
    INSERT INTO v2.JobTitle       (Id, Title)       VALUES (20, 'Manager'), (21, 'Engineer');
    INSERT INTO v2.EmployeeStatus (Id, StatusName)  VALUES (1, 'Active'), (4, 'Unknown');
    INSERT INTO stg.DepartmentMap VALUES ('Engineering', 10);
    INSERT INTO stg.JobTitleMap   VALUES ('Manager', 20), ('Engineer', 21);
    INSERT INTO stg.StatusMap     VALUES ('Active', 1);

    INSERT INTO v1.Employee (Id, FirstName, LastName, DepartmentName, JobTitle,
                              HireDate, AnnualSalary, Status, ManagerId)
    VALUES (1, 'Alice', 'Smith', 'Engineering', 'Manager',  '2018-01-01', 100000, 'Active', NULL),
           (2, 'Bob',   'Jones', 'Engineering', 'Engineer', '2020-01-01',  80000, 'Active', 1);

    EXEC etl.usp_MigrateEmployees;

    DECLARE @ManagerId INT = (SELECT ManagerId FROM v2.Employee WHERE Id = 2);
    EXEC tSQLt.AssertEquals 1, @ManagerId, 'Bob should have Alice (Id=1) as manager';
END;
GO

-- TEST 3: employee with valid phone → v2.EmployeePhone row created
CREATE OR ALTER PROCEDURE [MigrateEmployeesTests].[test_employee_with_valid_phone_gets_phone_record]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Employee';
    EXEC tSQLt.FakeTable 'v2.EmployeePhone';
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';
    EXEC tSQLt.FakeTable 'v2.Department';
    EXEC tSQLt.FakeTable 'v2.JobTitle';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';

    INSERT INTO v2.Department     (Id, Name)      VALUES (10, 'Engineering');
    INSERT INTO v2.JobTitle       (Id, Title)     VALUES (20, 'Engineer');
    INSERT INTO v2.EmployeeStatus (Id, StatusName) VALUES (1, 'Active'), (4, 'Unknown');
    INSERT INTO stg.DepartmentMap VALUES ('Engineering', 10);
    INSERT INTO stg.JobTitleMap   VALUES ('Engineer', 20);
    INSERT INTO stg.StatusMap     VALUES ('Active', 1);

    INSERT INTO v1.Employee (Id, FirstName, LastName, DepartmentName, JobTitle,
                              HireDate, AnnualSalary, Status)
    VALUES (1, 'Eve', 'Davis', 'Engineering', 'Engineer', '2020-01-01', 80000, 'Active');

    -- Pre-staged valid phone
    INSERT INTO stg.PhoneStaging (EmployeeId, RawPhone, ParsedDigits, Extension, PhoneTypeId, IsValid)
    VALUES (1, '5125550500', '5125550500', NULL, 1, 1);

    EXEC etl.usp_MigrateEmployees;

    DECLARE @PhoneCount INT = (SELECT COUNT(*) FROM v2.EmployeePhone WHERE EmployeeId = 1);
    DECLARE @PhoneNum VARCHAR(20) = (SELECT PhoneNumber FROM v2.EmployeePhone WHERE EmployeeId = 1);
    EXEC tSQLt.AssertEquals 1, @PhoneCount, 'Should have 1 phone record';
    EXEC tSQLt.AssertEquals '5125550500', @PhoneNum;
END;
GO

-- TEST 4: employee with NULL phone → no v2.EmployeePhone row
CREATE OR ALTER PROCEDURE [MigrateEmployeesTests].[test_employee_with_no_phone_has_no_phone_record]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'v2.Employee';
    EXEC tSQLt.FakeTable 'v2.EmployeePhone';
    EXEC tSQLt.FakeTable 'stg.DepartmentMap';
    EXEC tSQLt.FakeTable 'stg.JobTitleMap';
    EXEC tSQLt.FakeTable 'stg.StatusMap';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';
    EXEC tSQLt.FakeTable 'v2.Department';
    EXEC tSQLt.FakeTable 'v2.JobTitle';
    EXEC tSQLt.FakeTable 'v2.EmployeeStatus';

    INSERT INTO v2.Department     (Id, Name)       VALUES (10, 'Engineering');
    INSERT INTO v2.JobTitle       (Id, Title)      VALUES (20, 'Engineer');
    INSERT INTO v2.EmployeeStatus (Id, StatusName)  VALUES (1, 'Active'), (4, 'Unknown');
    INSERT INTO stg.DepartmentMap VALUES ('Engineering', 10);
    INSERT INTO stg.JobTitleMap   VALUES ('Engineer', 20);
    INSERT INTO stg.StatusMap     VALUES ('Active', 1);

    INSERT INTO v1.Employee (Id, FirstName, LastName, DepartmentName, JobTitle,
                              HireDate, AnnualSalary, Status, Phone)
    VALUES (1, 'Olivia', 'Martin', 'Engineering', 'Engineer', '2023-06-01', 75000, 'Active', NULL);
    -- stg.PhoneStaging intentionally empty

    EXEC etl.usp_MigrateEmployees;

    DECLARE @PhoneCount INT = (SELECT COUNT(*) FROM v2.EmployeePhone WHERE EmployeeId = 1);
    EXEC tSQLt.AssertEquals 0, @PhoneCount, 'Employee with NULL phone should have 0 phone records';
END;
GO
```

- [ ] **Step 2: Implement sql/etl/usp_MigrateEmployees.sql**

```sql
USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_MigrateEmployees
AS
BEGIN
    SET NOCOUNT ON;

    -- Pass 1: Insert all employees with ManagerId = NULL initially.
    -- This avoids self-referential FK violations when inserting
    -- employees before their managers are in the table.
    INSERT INTO v2.Employee
        (Id, FirstName, LastName, DepartmentId, JobTitleId,
         HireDate, TerminationDate, Email, ManagerId, StatusId, AnnualSalary)
    SELECT
        e.Id,
        e.FirstName,
        e.LastName,
        COALESCE(dm.v2Id,
            (SELECT TOP 1 Id FROM v2.Department ORDER BY Id)) AS DepartmentId,
        COALESCE(jm.v2Id,
            (SELECT TOP 1 Id FROM v2.JobTitle ORDER BY Id)) AS JobTitleId,
        e.HireDate,
        e.TerminationDate,
        e.Email,
        NULL,   -- ManagerId wired in pass 2
        COALESCE(sm.v2Id,
            (SELECT Id FROM v2.EmployeeStatus WHERE StatusName = 'Unknown')) AS StatusId,
        e.AnnualSalary
    FROM v1.Employee e
    LEFT JOIN stg.DepartmentMap dm ON dm.v1Name = LTRIM(RTRIM(e.DepartmentName))
    LEFT JOIN stg.JobTitleMap   jm ON jm.v1Title = LTRIM(RTRIM(e.JobTitle))
    LEFT JOIN stg.StatusMap     sm ON sm.v1Status = e.Status;

    -- Pass 2: Update ManagerId now that all employees exist in v2
    UPDATE v2e
    SET v2e.ManagerId = v1e.ManagerId
    FROM v2.Employee v2e
    JOIN v1.Employee v1e ON v2e.Id = v1e.Id
    WHERE v1e.ManagerId IS NOT NULL;

    -- Migrate valid phone numbers from staging
    INSERT INTO v2.EmployeePhone (EmployeeId, PhoneTypeId, PhoneNumber, Extension)
    SELECT EmployeeId, PhoneTypeId, ParsedDigits, Extension
    FROM stg.PhoneStaging
    WHERE IsValid = 1;
END;
GO
```

- [ ] **Step 3: Run the tests**

```bash
sqlcmd -S localhost,1433 -U sa -P "$SA_PASSWORD" -d HRMigration \
  -Q "EXEC tSQLt.Run 'MigrateEmployeesTests';"
```
Expected: 4 tests, 0 failures.

- [ ] **Step 4: Commit**

```bash
git add tests/MigrateEmployeesTests.sql sql/etl/usp_MigrateEmployees.sql
git commit -m "feat: usp_MigrateEmployees with 4 tSQLt tests — two-pass FK resolution"
```

---

## Task 15: usp_MigratePayroll — TDD

**Files:**
- Create: `tests/MigratePayrollTests.sql`
- Create: `sql/etl/usp_MigratePayroll.sql`

- [ ] **Step 1: Write tests — tests/MigratePayrollTests.sql**

```sql
USE HRMigration;
GO

EXEC tSQLt.NewTestClass 'MigratePayrollTests';
GO

CREATE OR ALTER PROCEDURE [MigratePayrollTests].[test_copies_single_payroll_row]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Payroll';
    EXEC tSQLt.FakeTable 'v2.Payroll';

    INSERT INTO v1.Payroll (Id, EmployeeId, PeriodStart, PeriodEnd,
                             GrossPay, Deductions, NetPay, ProcessedDate)
    VALUES (1, 42, '2024-01-01', '2024-01-15', 3000.00, 450.00, 2550.00, '2024-01-16');

    EXEC etl.usp_MigratePayroll;

    CREATE TABLE #Expected (Id INT, EmployeeId INT, PeriodStart DATE, PeriodEnd DATE,
                             GrossPay DECIMAL(12,2), Deductions DECIMAL(12,2),
                             NetPay DECIMAL(12,2), ProcessedDate DATE);
    INSERT INTO #Expected VALUES (1, 42, '2024-01-01', '2024-01-15', 3000.00, 450.00, 2550.00, '2024-01-16');

    EXEC tSQLt.AssertEqualsTable '#Expected', 'v2.Payroll';
END;
GO

CREATE OR ALTER PROCEDURE [MigratePayrollTests].[test_copies_multiple_payroll_rows]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Payroll';
    EXEC tSQLt.FakeTable 'v2.Payroll';

    INSERT INTO v1.Payroll (Id, EmployeeId, PeriodStart, PeriodEnd,
                             GrossPay, Deductions, NetPay, ProcessedDate)
    VALUES (1, 1, '2024-01-01','2024-01-15', 3000.00, 450.00, 2550.00, '2024-01-16'),
           (2, 1, '2024-01-16','2024-01-31', 3000.00, 450.00, 2550.00, '2024-02-01'),
           (3, 2, '2024-01-01','2024-01-15', 2500.00, 375.00, 2125.00, '2024-01-16');

    EXEC etl.usp_MigratePayroll;

    DECLARE @Count INT = (SELECT COUNT(*) FROM v2.Payroll);
    EXEC tSQLt.AssertEquals 3, @Count, 'All 3 payroll rows should be migrated';
END;
GO

CREATE OR ALTER PROCEDURE [MigratePayrollTests].[test_preserves_decimal_precision]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Payroll';
    EXEC tSQLt.FakeTable 'v2.Payroll';

    INSERT INTO v1.Payroll (Id, EmployeeId, PeriodStart, PeriodEnd,
                             GrossPay, Deductions, NetPay, ProcessedDate)
    VALUES (1, 7, '2024-01-01','2024-01-15', 4230.77, 1057.69, 3173.08, '2024-01-16');

    EXEC etl.usp_MigratePayroll;

    DECLARE @NetPay DECIMAL(12,2) = (SELECT NetPay FROM v2.Payroll WHERE Id = 1);
    EXEC tSQLt.AssertEquals 3173.08, @NetPay, 'Decimal precision should be preserved';
END;
GO
```

- [ ] **Step 2: Implement sql/etl/usp_MigratePayroll.sql**

```sql
USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_MigratePayroll
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO v2.Payroll
        (Id, EmployeeId, PeriodStart, PeriodEnd, GrossPay, Deductions, NetPay, ProcessedDate)
    SELECT
        Id, EmployeeId, PeriodStart, PeriodEnd, GrossPay, Deductions, NetPay, ProcessedDate
    FROM v1.Payroll;
END;
GO
```

- [ ] **Step 3: Run the tests**

```bash
sqlcmd -S localhost,1433 -U sa -P "$SA_PASSWORD" -d HRMigration \
  -Q "EXEC tSQLt.Run 'MigratePayrollTests';"
```
Expected: 3 tests, 0 failures.

- [ ] **Step 4: Commit**

```bash
git add tests/MigratePayrollTests.sql sql/etl/usp_MigratePayroll.sql
git commit -m "feat: usp_MigratePayroll with 3 tSQLt tests"
```

---

## Task 16: usp_RunFullMigration + Test Runner SQL

**Files:**
- Create: `sql/etl/usp_RunFullMigration.sql`
- Create: `tests/99_run_all_tests.sql`

- [ ] **Step 1: Create sql/etl/usp_RunFullMigration.sql**

```sql
USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_RunFullMigration
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRANSACTION;
    BEGIN TRY
        EXEC etl.usp_StageDepartments;
        EXEC etl.usp_StageJobTitles;
        EXEC etl.usp_StageEmployeeStatus;
        EXEC etl.usp_StagePhoneNumbers;
        EXEC etl.usp_MigrateEmployees;
        EXEC etl.usp_MigratePayroll;
        COMMIT TRANSACTION;
        PRINT 'Migration complete.';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        DECLARE @msg NVARCHAR(2048) = ERROR_MESSAGE();
        RAISERROR('Migration failed: %s', 16, 1, @msg);
    END CATCH;
END;
GO
```

- [ ] **Step 2: Create tests/99_run_all_tests.sql**

```sql
USE HRMigration;
GO
SET NOCOUNT ON;

-- Run all tSQLt test classes
EXEC tSQLt.RunAll;
GO

-- Output XML for capture by the shell script
EXEC tSQLt.XmlResultFormatter;
GO
```

- [ ] **Step 3: Commit**

```bash
git add sql/etl/usp_RunFullMigration.sql tests/99_run_all_tests.sql
git commit -m "feat: orchestration procedure and test runner SQL"
```

---

## Task 17: Shell Init Scripts

**Files:**
- Create: `scripts/init-db.sh`
- Create: `scripts/run-tests.sh`

- [ ] **Step 1: Create scripts/init-db.sh**

```bash
#!/bin/bash
set -e

SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
SERVER="${SQL_SERVER:-sqlserver}"
PASS="${SA_PASSWORD}"
TSQLT_VERSION="v1.0.8083.3529"

run_sql() {
    "$SQLCMD" -S "${SERVER},1433" -U sa -P "${PASS}" -No "$@"
}

echo "==> Bootstrapping database..."
run_sql -i /sql/00_bootstrap.sql

echo "==> Creating v1 schema..."
run_sql -i /sql/v1/01_schema.sql
run_sql -i /sql/v1/02_sample_data.sql

echo "==> Creating v2 schema..."
run_sql -i /sql/v2/01_schema.sql
run_sql -i /sql/v2/02_seed_data.sql

echo "==> Creating stg schema..."
run_sql -i /sql/stg/01_staging_tables.sql

echo "==> Creating etl schema..."
run_sql -d HRMigration -i /sql/etl/00_schema.sql

echo "==> Deploying ETL stored procedures..."
for f in /sql/etl/usp_*.sql; do
    echo "    $f"
    run_sql -d HRMigration -i "$f"
done

echo "==> Downloading tSQLt ${TSQLT_VERSION}..."
TSQLT_ZIP="/tmp/tSQLt.zip"
wget -q "https://github.com/tSQLt-org/tSQLt/releases/download/${TSQLT_VERSION}/tSQLt_${TSQLT_VERSION#v}.zip" \
     -O "${TSQLT_ZIP}"
mkdir -p /tmp/tSQLt
unzip -qo "${TSQLT_ZIP}" -d /tmp/tSQLt
cp /tmp/tSQLt/tSQLt.class.sql /reports/tSQLt.class.sql

echo "==> Installing tSQLt..."
run_sql -d HRMigration -i /reports/tSQLt.class.sql

echo "==> Deploying tSQLt test classes..."
for f in /tests/[0-9][0-9]_*.sql /tests/*Tests.sql; do
    [ -f "$f" ] || continue
    echo "    $f"
    run_sql -d HRMigration -i "$f"
done

echo "==> DB init complete."
```

- [ ] **Step 2: Create scripts/run-tests.sh**

```bash
#!/bin/bash
set -e

SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
SERVER="${SQL_SERVER:-sqlserver}"
PASS="${SA_PASSWORD}"
RAW_XML="/reports/tsqlt-raw.xml"

echo "==> Running tSQLt test suite..."

# Run all tests and capture XmlResultFormatter output
# -h -1 suppresses column headers; -W trims trailing whitespace; -y 0 sets unlimited column width
"$SQLCMD" \
    -S "${SERVER},1433" \
    -U sa \
    -P "${PASS}" \
    -d HRMigration \
    -Q "SET NOCOUNT ON; EXEC tSQLt.RunAll; EXEC tSQLt.XmlResultFormatter;" \
    -h -1 \
    -W \
    -y 0 \
    -No 2>/dev/null \
  | grep -E "^\s*<" \
  | sed 's/^[[:space:]]*//' \
  > "${RAW_XML}"

echo "==> Raw XML written to ${RAW_XML}"

# Print test summary to stdout
"$SQLCMD" \
    -S "${SERVER},1433" \
    -U sa \
    -P "${PASS}" \
    -d HRMigration \
    -Q "SELECT TestClass=Class, TestCase, Result FROM tSQLt.TestResult ORDER BY Class, TestCase;" \
    -No
```

- [ ] **Step 3: Make scripts executable (will be set in Dockerfile)**

Add to `docker/Dockerfile.init`:
```dockerfile
COPY scripts/ /scripts/
RUN chmod +x /scripts/*.sh
```

Update the full `docker/Dockerfile.init`:
```dockerfile
FROM ubuntu:22.04
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y curl apt-transport-https gnupg2 wget unzip

RUN curl -sSL https://packages.microsoft.com/keys/microsoft.asc | apt-key add - \
 && curl -sSL https://packages.microsoft.com/config/ubuntu/22.04/prod.list \
    > /etc/apt/sources.list.d/msprod.list \
 && apt-get update \
 && ACCEPT_EULA=Y apt-get install -y mssql-tools18 unixodbc-dev

ENV PATH="$PATH:/opt/mssql-tools18/bin"
```

(Scripts are mounted as a volume in docker-compose, so chmod happens inside the container on startup.)

Add `chmod +x` at the start of each `.sh` script as the first line after `set -e`, or make executable via the compose entrypoint:
```yaml
command: ["/bin/bash", "-c", "chmod +x /scripts/*.sh && /scripts/init-db.sh"]
```

Update docker-compose.yml `db-init` and `test-runner` commands to:
```yaml
db-init:
  command: ["/bin/bash", "-c", "chmod +x /scripts/*.sh && /scripts/init-db.sh"]
test-runner:
  command: ["/bin/bash", "-c", "chmod +x /scripts/*.sh && /scripts/run-tests.sh"]
```

- [ ] **Step 4: Commit**

```bash
git add scripts/init-db.sh scripts/run-tests.sh docker-compose.yml
git commit -m "feat: add shell init and test runner scripts"
```

---

## Task 18: PowerShell Report Converter

**Files:**
- Create: `scripts/convert-results.ps1`

Converts tSQLt XML → JUnit XML (test results) + Generic Coverage XML (SonarCloud format).

- [ ] **Step 1: Create scripts/convert-results.ps1**

```powershell
<#
.SYNOPSIS
    Converts tSQLt XmlResultFormatter output to JUnit XML and SonarCloud Generic Coverage XML.
.NOTES
    tSQLt XmlResultFormatter produces:
        <testResultSet>
          <test className="ClassName" testCaseName="TestName" result="Success|Failure|Error">
            <failure>message</failure>   (only on failure)
          </test>
        </testResultSet>

    SonarCloud Generic Test Execution format (sonar.testExecutionReportPaths):
        <testExecutions version="1">
          <file path="tests/ClassName.sql">
            <testCase name="TestName" duration="0"/>
            <testCase name="FailedTest" duration="0"><failure message="..."/></testCase>
          </file>
        </testExecutions>

    SonarCloud Generic Coverage format (sonar.coverageReportPaths):
        <coverage version="1">
          <file path="sql/etl/usp_Name.sql">
            <lineToCover lineNumber="1" covered="true"/>
          </file>
        </coverage>
#>
param(
    [string]$InputXml      = "/reports/tsqlt-raw.xml",
    [string]$JUnitOutput   = "/reports/junit-results.xml",
    [string]$CoverageOutput= "/reports/coverage.xml"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not (Test-Path $InputXml)) {
    Write-Error "tSQLt raw XML not found at $InputXml. Did run-tests.sh complete?"
    exit 1
}

[xml]$tsqlt = Get-Content $InputXml -Raw
$tests = @($tsqlt.testResultSet.test)

if ($tests.Count -eq 0) {
    Write-Warning "No test results found in $InputXml"
}

# ── JUnit XML ────────────────────────────────────────────────────────────────
$jUnit = [System.Xml.XmlDocument]::new()
$jUnit.AppendChild($jUnit.CreateXmlDeclaration("1.0","UTF-8",$null)) | Out-Null
$testsuites = $jUnit.CreateElement("testsuites")

$groups = $tests | Group-Object { $_.className }
foreach ($g in $groups) {
    $suite = $jUnit.CreateElement("testsuite")
    $suite.SetAttribute("name", $g.Name)
    $suite.SetAttribute("tests", $g.Count)
    $failCount = ($g.Group | Where-Object { $_.result -ne 'Success' }).Count
    $suite.SetAttribute("failures", $failCount)
    $suite.SetAttribute("errors", 0)
    $suite.SetAttribute("time", "0")

    foreach ($t in $g.Group) {
        $tc = $jUnit.CreateElement("testcase")
        $tc.SetAttribute("name", $t.testCaseName)
        $tc.SetAttribute("classname", $g.Name)
        $tc.SetAttribute("time", "0")

        if ($t.result -ne 'Success') {
            $msg = if ($t.failure) { $t.failure.InnerText } else { $t.result }
            $fail = $jUnit.CreateElement("failure")
            $fail.SetAttribute("message", $msg)
            $fail.SetAttribute("type", "FAILURE")
            $tc.AppendChild($fail) | Out-Null
        }
        $suite.AppendChild($tc) | Out-Null
    }
    $testsuites.AppendChild($suite) | Out-Null
}
$jUnit.AppendChild($testsuites) | Out-Null
$jUnit.Save($JUnitOutput)
Write-Host "JUnit results  → $JUnitOutput  ($($tests.Count) tests)"

# ── Generic Coverage XML ─────────────────────────────────────────────────────
# Map each tSQLt test class to the ETL procedure file it exercises
$coverageMap = [ordered]@{
    'StageDepartmentsTests'    = 'sql/etl/usp_StageDepartments.sql'
    'StageJobTitlesTests'      = 'sql/etl/usp_StageJobTitles.sql'
    'StageEmployeeStatusTests' = 'sql/etl/usp_StageEmployeeStatus.sql'
    'StagePhoneNumbersTests'   = 'sql/etl/usp_StagePhoneNumbers.sql'
    'MigrateEmployeesTests'    = 'sql/etl/usp_MigrateEmployees.sql'
    'MigratePayrollTests'      = 'sql/etl/usp_MigratePayroll.sql'
}

# A class is "covered" if it has ≥1 test and ALL tests pass
$classCovered = @{}
foreach ($g in $groups) {
    $allPass = ($g.Group | Where-Object { $_.result -ne 'Success' }).Count -eq 0
    $classCovered[$g.Name] = ($g.Count -gt 0) -and $allPass
}

$cov = [System.Xml.XmlDocument]::new()
$cov.AppendChild($cov.CreateXmlDeclaration("1.0","UTF-8",$null)) | Out-Null
$coverage = $cov.CreateElement("coverage")
$coverage.SetAttribute("version", "1")

foreach ($kvp in $coverageMap.GetEnumerator()) {
    $className = $kvp.Key
    $filePath  = $kvp.Value
    $covered   = $classCovered.ContainsKey($className) -and $classCovered[$className]

    $file = $cov.CreateElement("file")
    $file.SetAttribute("path", $filePath)

    $line = $cov.CreateElement("lineToCover")
    $line.SetAttribute("lineNumber", "1")
    $line.SetAttribute("covered", ($covered).ToString().ToLower())
    $file.AppendChild($line) | Out-Null
    $coverage.AppendChild($file) | Out-Null
}

$cov.AppendChild($coverage) | Out-Null
$cov.Save($CoverageOutput)
Write-Host "Coverage XML   → $CoverageOutput  ($($coverageMap.Count) procedures mapped)"
```

- [ ] **Step 2: Commit**

```bash
git add scripts/convert-results.ps1
git commit -m "feat: PowerShell converter for tSQLt XML → JUnit + Generic Coverage XML"
```

---

## Task 19: sonar-project.properties

**Files:**
- Create: `sonar-project.properties`

- [ ] **Step 1: Create sonar-project.properties**

```properties
sonar.projectKey=tsqlt-hr-migration-poc
sonar.projectName=HR Migration tSQLt POC
sonar.projectVersion=1.0

# T-SQL source files
sonar.sources=sql/etl,sql/v1,sql/v2,sql/stg
sonar.tests=tests
sonar.language=tsql
sonar.sourceEncoding=UTF-8

# Exclude tSQLt framework itself from analysis
sonar.exclusions=reports/**,docs/**

# Test results (Generic Test Execution format)
sonar.testExecutionReportPaths=reports/junit-results.xml

# Code coverage (SonarCloud Generic Coverage format)
sonar.coverageReportPaths=reports/coverage.xml
```

- [ ] **Step 2: Commit**

```bash
git add sonar-project.properties
git commit -m "feat: add sonar-project.properties for SonarCloud integration"
```

---

## Task 20: End-to-End Verification

- [ ] **Step 1: Copy .env.example to .env if not done yet**

```bash
cp .env.example .env
# Set SA_PASSWORD to e.g. "TsqltPoc1!" (min 8 chars, upper+lower+digit+symbol)
```

- [ ] **Step 2: Run docker compose and observe output**

```bash
docker compose up --build
```
Expected sequence of output:
```
sqlserver    | SQL Server is now ready for client connections.
db-init      | ==> Bootstrapping database...
db-init      | ==> Creating v1 schema...
db-init      | ==> Creating v2 schema...
db-init      | ==> Creating stg schema...
db-init      | ==> Creating etl schema...
db-init      | ==> Deploying ETL stored procedures...
db-init      | ==> Downloading tSQLt ...
db-init      | ==> Installing tSQLt...
db-init      | ==> Deploying tSQLt test classes...
db-init      | ==> DB init complete.
test-runner  | ==> Running tSQLt test suite...
test-runner  | [class/test table printed here]
report-gen   | JUnit results  → /reports/junit-results.xml  (23 tests)
report-gen   | Coverage XML   → /reports/coverage.xml  (6 procedures mapped)
```

- [ ] **Step 3: Verify reports exist**

```bash
ls -la reports/
```
Expected:
```
reports/tsqlt-raw.xml
reports/junit-results.xml
reports/coverage.xml
reports/tSQLt.class.sql   (downloaded during init)
```

- [ ] **Step 4: Spot-check junit-results.xml**

```bash
grep -c '<testcase' reports/junit-results.xml
```
Expected: `23` (StageDepartments:4 + StageJobTitles:3 + StageEmployeeStatus:3 + StagePhoneNumbers:6 + MigrateEmployees:4 + MigratePayroll:3)

```bash
grep 'failures="[^0]"' reports/junit-results.xml
```
Expected: no output (zero failures)

- [ ] **Step 5: Spot-check coverage.xml**

```bash
cat reports/coverage.xml
```
Expected: 6 `<file>` elements, each with `covered="true"`.

- [ ] **Step 6: Verify migration ran correctly (optional manual check)**

```bash
docker compose exec sqlserver /opt/mssql-tools18/bin/sqlcmd \
  -S localhost -U sa -P "$SA_PASSWORD" -d HRMigration -No \
  -Q "SELECT COUNT(*) AS EmployeeCount FROM v2.Employee;
      SELECT COUNT(*) AS PhoneCount FROM v2.EmployeePhone;
      SELECT COUNT(*) AS PayrollCount FROM v2.Payroll;"
```
Expected:
```
EmployeeCount: 15
PhoneCount:    12   (15 employees − 2 NULL phones (IDs 4,15) − 1 invalid text (ID 11))
PayrollCount:  20
```

- [ ] **Step 7: Final commit**

```bash
git add .
git commit -m "feat: complete tSQLt HR migration POC — all tests green, reports generated"
```
