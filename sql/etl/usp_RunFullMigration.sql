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
