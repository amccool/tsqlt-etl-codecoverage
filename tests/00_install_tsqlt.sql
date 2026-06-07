-- tSQLt framework installation placeholder.
-- This file is replaced at runtime by scripts/init-db.sh with the downloaded tSQLt.class.sql.
--
-- Prerequisites (all set by sql/00_bootstrap.sql):
--   EXEC sp_configure 'clr enabled', 1
--   EXEC sp_configure 'clr strict security', 0
--   ALTER DATABASE HRMigration SET TRUSTWORTHY ON
PRINT 'tSQLt placeholder - replaced by init-db.sh with downloaded tSQLt.class.sql';
