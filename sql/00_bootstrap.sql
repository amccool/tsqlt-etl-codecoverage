USE master;
GO

-- Enable CLR (required by tSQLt which uses CLR assemblies)
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
EXEC sp_configure 'clr enabled', 1;
RECONFIGURE;
-- Disable CLR strict security so unsigned assemblies (tSQLt) can load (SQL Server 2017+)
EXEC sp_configure 'clr strict security', 0;
RECONFIGURE;

-- Create database
IF DB_ID('HRMigration') IS NULL
    CREATE DATABASE HRMigration;
GO

-- TRUSTWORTHY required for tSQLt CLR assembly to load
ALTER DATABASE HRMigration SET TRUSTWORTHY ON;
GO

USE HRMigration;
GO
