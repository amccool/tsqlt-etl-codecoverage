USE HRMigration;
GO

-- EmployeeStatus: fixed reference values — v1 free-text status strings map to these IDs
SET IDENTITY_INSERT v2.EmployeeStatus ON;
INSERT INTO v2.EmployeeStatus (Id, StatusName) VALUES
    (1, 'Active'),
    (2, 'Terminated'),
    (3, 'On Leave'),
    (4, 'Unknown');
SET IDENTITY_INSERT v2.EmployeeStatus OFF;

-- PhoneType: all v1 phones default to Work (Id=1) during migration
SET IDENTITY_INSERT v2.PhoneType ON;
INSERT INTO v2.PhoneType (Id, TypeName) VALUES
    (1, 'Work'),
    (2, 'Mobile'),
    (3, 'Home');
SET IDENTITY_INSERT v2.PhoneType OFF;
