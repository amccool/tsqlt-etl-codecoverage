USE HRMigration;
GO

CREATE OR ALTER PROCEDURE etl.usp_StagePhoneNumbers
AS
BEGIN
    SET NOCOUNT ON;

    TRUNCATE TABLE stg.PhoneStaging;

    ;WITH PhoneSplit AS (
        -- Locate the 'ext' keyword (case-insensitive) to separate main number from extension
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
    Cleaned AS (
        SELECT
            Id,
            RawPhone,
            -- Strip all common non-digit characters from the main phone number
            REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
            REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(
            REPLACE(
                MainPart,
                '(',''),')',''),'-',''),'.',''),' ',''),
                '+',''),'/',''),'#',''),',',''),'x',''),
                'X','') AS ParsedDigits,
            -- Strip formatting from the raw extension text
            CASE WHEN RawExt IS NOT NULL
                 THEN REPLACE(REPLACE(REPLACE(REPLACE(RawExt,' ',''),'-',''),'.',''),',','')
                 ELSE NULL
            END AS Extension
        FROM Separated
    )
    INSERT INTO stg.PhoneStaging
        (EmployeeId, RawPhone, ParsedDigits, Extension, PhoneTypeId, IsValid)
    SELECT
        Id,
        RawPhone,
        ParsedDigits,
        NULLIF(Extension, ''),
        1, -- Default all migrated phones to PhoneType 'Work'
        CASE
            WHEN LEN(ParsedDigits) IN (10, 11)
             AND ParsedDigits NOT LIKE '%[^0-9]%'
            THEN 1
            ELSE 0
        END
    FROM Cleaned;
END;
GO
