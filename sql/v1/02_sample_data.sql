USE HRMigration;
GO

INSERT INTO v1.Employee
    (Id, FirstName, LastName, DepartmentName, JobTitle,
     HireDate, TerminationDate, Email, Phone, ManagerId, AnnualSalary, Status)
VALUES
-- Directors (no manager)
(1,  'Alice',   'Smith',    'Engineering', 'VP of Engineering',        '2015-03-01', NULL,         'alice.smith@hrpoc.com',    '(512) 555-0100',         NULL, 140000.00, 'Active'),
(2,  'Bob',     'Johnson',  'HR',          'HR Director',              '2016-07-15', NULL,         'bob.johnson@hrpoc.com',    '512.555.0200',            NULL, 120000.00, 'Active'),
(3,  'Carol',   'Williams', 'Finance',     'Finance Director',         '2014-11-01', NULL,         'carol.williams@hrpoc.com', '(512) 555-0300 ext 12',   NULL, 130000.00, 'Active'),
(4,  'David',   'Brown',    'Marketing',   'Marketing Director',       '2017-05-20', NULL,         'david.brown@hrpoc.com',    NULL,                      NULL, 115000.00, 'Active'),
-- Engineering team (ManagerId = 1)
(5,  'Eve',     'Davis',    'Engineering', 'Senior Software Engineer', '2018-02-14', NULL,         'eve.davis@hrpoc.com',      '5125550500',              1,    110000.00, 'Active'),
(6,  'Frank',   'Miller',   'Engineering', 'Software Engineer',        '2020-06-01', NULL,         'frank.miller@hrpoc.com',   '(512) 555-0600 ext 6',    1,     90000.00, 'Active'),
(7,  'Grace',   'Wilson',   'Engineering', 'Software Engineer',        '2021-09-13', '2023-04-30', 'grace.wilson@hrpoc.com',   '+1-512-555-0700',         1,     88000.00, 'Terminated'),
-- HR team (ManagerId = 2)
(8,  'Henry',   'Moore',    'HR',          'HR Generalist',            '2019-03-01', NULL,         'henry.moore@hrpoc.com',    '512-555-0800',            2,     72000.00, 'Active'),
(9,  'Iris',    'Taylor',   'HR',          'Recruiter',                '2021-01-15', NULL,         'iris.taylor@hrpoc.com',    '(512) 555-0900',          2,     68000.00, 'On Leave'),
-- Finance team (ManagerId = 3)
(10, 'Jack',    'Anderson', 'Finance',     'Senior Accountant',        '2017-08-01', NULL,         'jack.anderson@hrpoc.com',  '(512) 555-1000 ext 10',   3,     95000.00, 'Active'),
(11, 'Karen',   'Thomas',   'Finance',     'Accountant',               '2022-03-15', NULL,         'karen.thomas@hrpoc.com',   'call the office',         3,     75000.00, 'Active'),
-- Marketing team (ManagerId = 4)
(12, 'Leo',     'Jackson',  'Marketing',   'Marketing Manager',        '2018-11-01', NULL,         'leo.jackson@hrpoc.com',    '5125551200',              4,    100000.00, 'Active'),
(13, 'Maria',   'White',    'Marketing',   'Marketing Analyst',        '2022-07-01', NULL,         'maria.white@hrpoc.com',    '(512) 555-1300',          4,     72000.00, 'Active'),
-- Messy data: padded dept name, lowercase status (exercises trim + case-insensitive normalisation)
(14, 'Nathan',  'Harris',   '  Engineering  ', 'Software Engineer',    '2023-01-09', NULL,         'nathan.harris@hrpoc.com',  '512.555.1400',            1,     85000.00, 'active'),
-- No phone (exercises NULL-skip in phone staging)
(15, 'Olivia',  'Martin',   'Engineering', 'Junior Software Engineer', '2023-06-01', NULL,         'olivia.martin@hrpoc.com',  NULL,                      5,     75000.00, 'Active');

-- 20 payroll rows: 2 bi-weekly periods for 10 non-director active/terminated employees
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
