USE HRMigration;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'stg')
    EXEC('CREATE SCHEMA stg');
GO

-- Maps v1 free-text DepartmentName to v2.Department.Id
CREATE TABLE stg.DepartmentMap (
    v1Name  VARCHAR(100)    NOT NULL CONSTRAINT PK_stg_DepartmentMap PRIMARY KEY,
    v2Id    INT             NOT NULL
);

-- Maps v1 free-text JobTitle to v2.JobTitle.Id
CREATE TABLE stg.JobTitleMap (
    v1Title VARCHAR(100)    NOT NULL CONSTRAINT PK_stg_JobTitleMap PRIMARY KEY,
    v2Id    INT             NOT NULL
);

-- Maps v1 free-text Status to v2.EmployeeStatus.Id
CREATE TABLE stg.StatusMap (
    v1Status    VARCHAR(20) NOT NULL CONSTRAINT PK_stg_StatusMap PRIMARY KEY,
    v2Id        INT         NOT NULL
);

-- Parsed/validated phone numbers, ready to load into v2.EmployeePhone
-- IsValid=1 rows are promoted; IsValid=0 rows are discarded after migration
CREATE TABLE stg.PhoneStaging (
    EmployeeId      INT             NOT NULL,
    RawPhone        VARCHAR(30)     NULL,
    ParsedDigits    VARCHAR(20)     NULL,
    Extension       VARCHAR(10)     NULL,
    PhoneTypeId     INT             NOT NULL CONSTRAINT DF_stg_Phone_Type DEFAULT 1,
    IsValid         BIT             NOT NULL CONSTRAINT DF_stg_Phone_Valid DEFAULT 0
);
