USE HRMigration;
GO
SET NOCOUNT ON;
GO

-- Execute all registered tSQLt test classes
EXEC tSQLt.RunAll;
GO

-- Emit XML result set for capture by run-tests.sh
EXEC tSQLt.XmlResultFormatter;
GO
