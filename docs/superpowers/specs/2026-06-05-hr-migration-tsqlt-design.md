# HR/Payroll v1→v2 Migration — tSQLt POC Design

**Date:** 2026-06-05  
**Purpose:** Personal learning — tSQLt unit testing, ELT patterns, SonarCloud coverage integration  
**Approach:** Single database, schemas as namespaces (Approach A)

---

## 1. Database Architecture

One SQL Server database: `HRMigration`

| Schema | Role |
|--------|------|
| `v1`   | Source (flat, denormalised HR app) |
| `v2`   | Target (normalised HR app) |
| `stg`  | Staging / mapping tables used during transforms |
| `etl`  | ELT stored procedures (transforms) |
| `tSQLt`| tSQLt framework (installed by tSQLt.class.sql) |

---

## 2. v1 Schema — Flat HR App

```
v1.Employee
  Id             INT PK
  FirstName      VARCHAR(100)
  LastName       VARCHAR(100)
  DepartmentName VARCHAR(100)   -- free text, not FK
  JobTitle       VARCHAR(100)   -- free text, not FK
  HireDate       DATE
  TerminationDate DATE NULL
  Email          VARCHAR(255)
  Phone          VARCHAR(30)    -- free text e.g. "(512) 555-0100 ext 42"
  ManagerId      INT NULL FK → v1.Employee
  AnnualSalary   DECIMAL(12,2)
  Status         VARCHAR(20)    -- 'Active', 'Terminated', 'OnLeave' etc (free text)

v1.Payroll
  Id             INT PK
  EmployeeId     INT FK → v1.Employee
  PeriodStart    DATE
  PeriodEnd      DATE
  GrossPay       DECIMAL(12,2)
  Deductions     DECIMAL(12,2)
  NetPay         DECIMAL(12,2)
  ProcessedDate  DATE
```

---

## 3. v2 Schema — Normalised HR App

### Lookup tables (seeded, not migrated)
```
v2.EmployeeStatus  (Id, StatusName)        -- Active, Terminated, OnLeave, Unknown
v2.PhoneType       (Id, TypeName)          -- Work, Mobile, Home
```

### Dimension tables (populated by migration)
```
v2.Department  (Id, Name, CostCenter NULL)
v2.JobTitle    (Id, Title)
```

### Fact tables
```
v2.Employee
  Id             INT PK
  FirstName      VARCHAR(100)
  LastName       VARCHAR(100)
  DepartmentId   INT FK → v2.Department
  JobTitleId     INT FK → v2.JobTitle
  HireDate       DATE
  TerminationDate DATE NULL
  Email          VARCHAR(255)
  ManagerId      INT NULL FK → v2.Employee
  StatusId       INT FK → v2.EmployeeStatus
  AnnualSalary   DECIMAL(12,2)

v2.EmployeePhone
  Id             INT PK
  EmployeeId     INT FK → v2.Employee
  PhoneTypeId    INT FK → v2.PhoneType
  PhoneNumber    VARCHAR(20)    -- normalised digits only e.g. "5125550100"
  Extension      VARCHAR(10) NULL

v2.Payroll
  Id             INT PK
  EmployeeId     INT FK → v2.Employee
  PeriodStart    DATE
  PeriodEnd      DATE
  GrossPay       DECIMAL(12,2)
  Deductions     DECIMAL(12,2)
  NetPay         DECIMAL(12,2)
  ProcessedDate  DATE
```

---

## 4. Staging Schema

Staging tables exist only during migration and are cleaned up after.

```
stg.DepartmentMap   (v1Name VARCHAR(100), v2Id INT)
stg.JobTitleMap     (v1Title VARCHAR(100), v2Id INT)
stg.StatusMap       (v1Status VARCHAR(20), v2Id INT)
stg.PhoneStaging    (EmployeeId INT, RawPhone VARCHAR(30),
                     ParsedDigits VARCHAR(20), Extension VARCHAR(10),
                     PhoneTypeId INT, IsValid BIT)
```

---

## 5. ELT Stored Procedures (schema: `etl`)

Execution order matters — each procedure depends on the one above it.

| # | Procedure | Input → Output | Interesting pattern |
|---|-----------|----------------|---------------------|
| 1 | `usp_StageDepartments`    | v1.Employee.DepartmentName → stg.DepartmentMap + v2.Department | Dedup + normalise |
| 2 | `usp_StageJobTitles`      | v1.Employee.JobTitle → stg.JobTitleMap + v2.JobTitle | Dedup |
| 3 | `usp_StageEmployeeStatus` | v1.Employee.Status → stg.StatusMap (maps to v2.EmployeeStatus seed) | Lookup normalisation |
| 4 | `usp_StagePhoneNumbers`   | v1.Employee.Phone → stg.PhoneStaging | Free-text parsing (regex via LIKE/PATINDEX) |
| 5 | `usp_MigrateEmployees`    | v1.Employee + all staging maps → v2.Employee + v2.EmployeePhone | FK wiring |
| 6 | `usp_MigratePayroll`      | v1.Payroll → v2.Payroll | Passthrough with FK remap |
| 7 | `usp_RunFullMigration`    | Orchestrates 1–6 with ROLLBACK on any failure | Orchestration |

---

## 6. tSQLt Test Structure

One tSQLt test class per transform procedure.

| Test class | Key test cases |
|------------|----------------|
| `StageDepartmentsTests` | deduplication of repeated names; NULL dept name → default; TRIM of whitespace |
| `StageJobTitlesTests`   | basic migration; empty string handling |
| `StagePhoneNumbersTests`| US 10-digit with area code; with extension; non-numeric input; NULL; already clean |
| `MigrateEmployeesTests` | employee with valid dept/title/status; self-referential manager chain; employee with no phone |
| `MigratePayrollTests`   | payroll row maps to correct v2 employee |

Test pattern: FakeTable v1 source + stg maps → call transform → AssertEqualsTable on v2 output.

---

## 7. SonarCloud / SonarQube Coverage Pipeline

```
tSQLt XML output
      │
      ▼ (convert-results.ps1)
  ┌─────────────────────────────────────────────┐
  │  JUnit XML          →  sonar.testExecutionReportPaths │
  │  Cobertura XML      →  sonar.coverageReportPaths      │
  └─────────────────────────────────────────────┘
      │
      ▼
  sonar-scanner (in Docker)
      │
      ▼
  SonarCloud dashboard
```

Coverage strategy: each ELT stored-procedure file is a "source file". If its corresponding test class ran ≥1 passing test, the file is marked 100% covered at the file level. This is procedure-level granularity (not line-level), which is the practical ceiling for T-SQL without instrumentation tooling.

---

## 8. Docker Compose Layout

```
services:
  sqlserver:       mcr.microsoft.com/mssql/server:2022-latest
  db-init:         custom image — runs all SQL scripts via sqlcmd, waits for sqlserver health
  test-runner:     same image — runs tSQLt, captures XML output
  report-gen:      mcr.microsoft.com/powershell — converts XML, optionally runs sonar-scanner
```

All report artifacts written to `./reports/` (bind-mounted volume).

---

## 9. File Structure

```
tSQLt-poc/
├── docker-compose.yml
├── sonar-project.properties
├── .env.example
├── docs/superpowers/specs/   ← this file
├── sql/
│   ├── 00_bootstrap.sql          -- enable CLR, create DB
│   ├── v1/
│   │   ├── 01_schema.sql
│   │   └── 02_sample_data.sql    -- ~15 employees, ~30 payroll rows
│   ├── v2/
│   │   ├── 01_schema.sql
│   │   └── 02_seed_data.sql      -- EmployeeStatus, PhoneType lookups
│   ├── stg/
│   │   └── 01_staging_tables.sql
│   ├── etl/
│   │   ├── usp_StageDepartments.sql
│   │   ├── usp_StageJobTitles.sql
│   │   ├── usp_StageEmployeeStatus.sql
│   │   ├── usp_StagePhoneNumbers.sql
│   │   ├── usp_MigrateEmployees.sql
│   │   ├── usp_MigratePayroll.sql
│   │   └── usp_RunFullMigration.sql
│   └── tests/
│       ├── 00_install_tsqlt.sql
│       ├── StageDepartmentsTests.sql
│       ├── StageJobTitlesTests.sql
│       ├── StagePhoneNumbersTests.sql
│       ├── MigrateEmployeesTests.sql
│       ├── MigratePayrollTests.sql
│       └── 99_run_all_tests.sql
├── scripts/
│   ├── init-db.sh              -- deploy schema + data + tSQLt + transforms
│   ├── run-tests.sh            -- execute tSQLt, write XML to /reports
│   └── convert-results.ps1     -- tSQLt XML → JUnit + Cobertura XML
└── reports/                    -- gitignored, bind-mounted in Docker
    ├── tsqlt-raw.xml
    ├── junit-results.xml
    └── coverage.xml
```
