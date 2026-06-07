# tSQLt ELT Code Coverage POC

A fully-Dockerised proof-of-concept demonstrating:

- **ELT transforms** — SQL Server stored procedures migrating a flat HR/payroll v1 schema to a normalised v2 schema
- **tSQLt unit tests** — TDD-written tests for every transform, run in CI
- **SonarCloud integration** — test results and procedure-level coverage imported into SonarCloud on every push

[![CI](https://github.com/amccool/tsqlt-etl-codecoverage/actions/workflows/ci.yml/badge.svg)](https://github.com/amccool/tsqlt-etl-codecoverage/actions/workflows/ci.yml)
[![Quality Gate Status](https://sonarcloud.io/api/project_badges/measure?project=amccool_tsqlt-etl-codecoverage&metric=alert_status)](https://sonarcloud.io/project/overview?id=amccool_tsqlt-etl-codecoverage)
[![Coverage](https://sonarcloud.io/api/project_badges/measure?project=amccool_tsqlt-etl-codecoverage&metric=coverage)](https://sonarcloud.io/project/overview?id=amccool_tsqlt-etl-codecoverage)
[![Tests](https://sonarcloud.io/api/project_badges/measure?project=amccool_tsqlt-etl-codecoverage&metric=tests)](https://sonarcloud.io/project/overview?id=amccool_tsqlt-etl-codecoverage)

---

## Quick start

```bash
cp .env.example .env
# Edit .env — set SA_PASSWORD to any value meeting SQL Server complexity:
#   8+ chars, upper + lower + digit + symbol  (e.g. MyP@ss123!)

docker compose up --build
```

On completion, `reports/` contains:

| File | Contents |
|---|---|
| `reports/junit-results.xml` | Generic Test Execution XML (SonarCloud) |
| `reports/coverage.xml` | Generic Coverage XML (SonarCloud) |

---

## What this project demonstrates

### The imaginary application

A fictional HR/payroll system that underwent a schema redesign. The v1 schema is flat and denormalised — common in early-stage applications. The v2 schema normalises lookup data into proper dimension tables, exactly the kind of migration a real data engineering team would face.

### The migration patterns

Two real-world ELT patterns are demonstrated:

**1. Lookup normalisation** — free-text columns replaced by foreign keys to dimension tables

| v1 column | v2 replacement |
|---|---|
| `Employee.DepartmentName VARCHAR(100)` | `Employee.DepartmentId → Department(Id, Name)` |
| `Employee.JobTitle VARCHAR(100)` | `Employee.JobTitleId → JobTitle(Id, Title)` |
| `Employee.Status VARCHAR(20)` | `Employee.StatusId → EmployeeStatus(Id, StatusName)` |

**2. Data type / format normalisation** — free-text phone field parsed into structured components

| v1 column | v2 replacement |
|---|---|
| `Employee.Phone VARCHAR(30)` — e.g. `"(512) 555-0100 ext 42"` | `EmployeePhone(PhoneNumber, Extension, PhoneTypeId)` |

---

## Architecture

```
┌─────────────────────────────────────────────────────┐
│              SQL Server — HRMigration DB             │
│                                                     │
│  v1 schema          stg schema       v2 schema      │
│  ─────────          ──────────       ─────────      │
│  Employee ──────►  DepartmentMap ──► Department     │
│  Payroll            JobTitleMap  ──► JobTitle       │
│                     StatusMap   ──► EmployeeStatus  │
│                     PhoneStaging──► EmployeePhone   │
│                                     Employee        │
│                                     Payroll         │
│                                                     │
│  etl schema: 7 stored procedures (transforms)       │
│  tSQLt:      6 test classes, 23 unit tests          │
└─────────────────────────────────────────────────────┘
```

### Database schemas

| Schema | Role |
|---|---|
| `v1` | Source — flat, denormalised HR app (15 employees, 20 payroll rows) |
| `v2` | Target — normalised HR app with lookup tables and typed phone numbers |
| `stg` | Staging — mapping tables populated during migration, consumed by final load |
| `etl` | Transforms — stored procedures that orchestrate the v1 → v2 migration |

### ELT execution order

```
etl.usp_StageDepartments      extract distinct dept names → v2.Department + stg.DepartmentMap
etl.usp_StageJobTitles        extract distinct job titles → v2.JobTitle + stg.JobTitleMap
etl.usp_StageEmployeeStatus   map free-text status → v2.EmployeeStatus (case-insensitive, Unknown fallback)
etl.usp_StagePhoneNumbers     parse free-text phones → stg.PhoneStaging (validates 10/11 digit US numbers)
etl.usp_MigrateEmployees      load v2.Employee (two-pass for self-referential ManagerId FK)
etl.usp_MigratePayroll        copy v1.Payroll → v2.Payroll (passthrough with FK remap)
etl.usp_RunFullMigration      orchestrator — runs all 6 above in a single transaction
```

---

## Phone number parsing

`usp_StagePhoneNumbers` demonstrates regex-free T-SQL parsing using chained `REPLACE()` calls and `CHARINDEX()`:

| Input (v1.Employee.Phone) | ParsedDigits | Extension | IsValid |
|---|---|---|---|
| `(512) 555-0100` | `5125550100` | `NULL` | 1 |
| `512.555.0101` | `5125550101` | `NULL` | 1 |
| `(512) 555-0102 ext 42` | `5125550102` | `42` | 1 |
| `+1-512-555-0700` | `15125550700` | `NULL` | 1 |
| `call the office` | `calltheoffice` | `NULL` | 0 |
| `NULL` | _(no row)_ | — | — |

Only rows with `IsValid = 1` (10 or 11 digit result) are promoted to `v2.EmployeePhone`.

---

## tSQLt tests

Tests follow the **Fake → Arrange → Act → Assert** pattern. `tSQLt.FakeTable` replaces real tables with empty constraint-free clones for the duration of each test, then rolls back — no test data leaks between tests.

```sql
CREATE OR ALTER PROCEDURE [StagePhoneNumbersTests].[test_parses_phone_with_extension]
AS
BEGIN
    EXEC tSQLt.FakeTable 'v1.Employee';
    EXEC tSQLt.FakeTable 'stg.PhoneStaging';

    INSERT INTO v1.Employee (Id, Phone, ...) VALUES (1, '(512) 555-0102 ext 42', ...);

    EXEC etl.usp_StagePhoneNumbers;

    DECLARE @Digits VARCHAR(20) = (SELECT ParsedDigits FROM stg.PhoneStaging WHERE EmployeeId = 1);
    EXEC tSQLt.AssertEquals '5125550102', @Digits;
END;
```

| Test class | Tests | What it covers |
|---|---|---|
| `StageDepartmentsTests` | 4 | Dedup, whitespace trim, NULL skip, mapping table |
| `StageJobTitlesTests` | 3 | Dedup, NULL skip, mapping table |
| `StageEmployeeStatusTests` | 3 | Exact match, Unknown fallback, case-insensitive match |
| `StagePhoneNumbersTests` | 6 | US format, dotted, extension, garbage, NULL, international |
| `MigrateEmployeesTests` | 4 | FK lookups, manager chain, valid phone, NULL phone |
| `MigratePayrollTests` | 3 | Single row, multiple rows, decimal precision |
| **Total** | **23** | |

---

## Coverage — what the 100% actually means

SonarCloud reports **100% coverage**, but this is **procedure-level coverage**, not line-level.

SQL Server has no built-in statement instrumentation, so tSQLt cannot report which lines executed. Instead, the PowerShell report generator (`scripts/convert-results.ps1`) applies this rule:

> If a test class ran ≥1 test **and all tests passed** → the corresponding stored-procedure file is marked **covered**.

Each `.sql` file appears in SonarCloud as a single synthetic line — either covered or not. This enforces the contract _"every ETL procedure must have a passing test class"_, but does not measure branch or path coverage within a procedure.

For true line-level T-SQL coverage, see [SQLCover](https://github.com/GoEddie/SQLCover).

---

## Docker Compose services

| Service | Image | Role |
|---|---|---|
| `sqlserver` | `mcr.microsoft.com/mssql/server:2022-latest` | SQL Server — stays up while the others run |
| `db-init` | custom (Ubuntu + sqlcmd) | Deploys schemas, downloads + installs tSQLt, deploys test classes |
| `test-runner` | same | `EXEC tSQLt.RunAll` — exits non-zero if any test fails |
| `report-gen` | `mcr.microsoft.com/powershell` | Queries `tSQLt.TestResult` via `SqlClient`, writes both XML reports |

---

## CI/CD — GitHub Actions

The workflow (`.github/workflows/ci.yml`) runs on every push to `main` and on pull requests:

```
Checkout → Start SQL Server → Wait healthy → db-init → test-runner → report-gen → SonarCloud Scan
```

### Required secrets

| Secret | Where to get it |
|---|---|
| `SA_PASSWORD` | Any value meeting SQL Server complexity (8+ chars, mixed case, digit, symbol) |
| `SONAR_TOKEN` | SonarCloud → My Account → Security → Generate Token |

### SonarCloud setup

1. [sonarcloud.io](https://sonarcloud.io) → sign in with GitHub → Analyze new project → select this repo
2. Administration → Analysis Method → switch to **CI-based analysis** (disable Automatic Analysis)
3. Add `SONAR_TOKEN` to GitHub repo secrets

---

## SonarCloud notes

- The PL/SQL analyser is used for `.sql` files (SonarCloud's closest match to T-SQL on the free tier). Parse warnings on `USE`/`GO` statements are expected and non-fatal.
- The quality gate is evaluated on **new code only** — existing PL/SQL false-positive bugs don't block the gate.
- Test results and coverage are imported via the Generic Test Execution and Generic Coverage XML formats, not JUnit.

---

## Project structure

```
.
├── docker-compose.yml
├── sonar-project.properties
├── .env.example
├── docker/
│   └── Dockerfile.init          # Ubuntu + sqlcmd (used by db-init and test-runner)
├── sql/
│   ├── 00_bootstrap.sql         # Enable CLR, create HRMigration DB
│   ├── v1/                      # Flat source schema + 15-employee sample dataset
│   ├── v2/                      # Normalised target schema + EmployeeStatus/PhoneType seed data
│   ├── stg/                     # Staging/mapping tables
│   └── etl/                     # 7 ELT stored procedures
├── tests/                       # tSQLt test classes (one per ETL procedure)
├── scripts/
│   ├── init-db.sh               # Deploy everything, download + install tSQLt
│   ├── run-tests.sh             # EXEC tSQLt.RunAll, exit on failure
│   └── convert-results.ps1      # SqlClient → tSQLt.TestResult → XML reports
├── reports/                     # Generated at runtime, gitignored (bind-mounted in Docker)
└── .github/workflows/ci.yml     # GitHub Actions pipeline
```
