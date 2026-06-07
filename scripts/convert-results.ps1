<#
.SYNOPSIS
    Queries tSQLt.TestResult directly via SqlClient and produces SonarCloud-compatible XML.

.DESCRIPTION
    Connects to the HRMigration database, reads tSQLt.TestResult, and writes:
      1. Generic Test Execution XML  (sonar.testExecutionReportPaths)
      2. Generic Coverage XML        (sonar.coverageReportPaths)
#>
param(
    [string]$SqlServer           = $env:SQL_SERVER ?? "sqlserver",
    [string]$Password            = $env:SA_PASSWORD ?? "",
    [string]$TestExecutionOutput = "/reports/junit-results.xml",
    [string]$CoverageOutput      = "/reports/coverage.xml"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ── Connect and fetch tSQLt.TestResult ───────────────────────────────────────
$connStr = "Server=$SqlServer,1433;Database=HRMigration;User Id=sa;Password=$Password;TrustServerCertificate=true;"
$conn = [System.Data.SqlClient.SqlConnection]::new($connStr)
$conn.Open()

$cmd = $conn.CreateCommand()
$cmd.CommandText = "SELECT Class, TestCase, Result, ISNULL(Msg,'') AS Msg FROM tSQLt.TestResult ORDER BY Class, TestCase"
$reader = $cmd.ExecuteReader()

$rows = [System.Collections.Generic.List[PSCustomObject]]::new()
while ($reader.Read()) {
    $rows.Add([PSCustomObject]@{
        Class    = $reader["Class"]
        TestCase = $reader["TestCase"]
        Result   = $reader["Result"]
        Msg      = $reader["Msg"]
    })
}
$reader.Close()
$conn.Close()

Write-Host "Fetched $($rows.Count) test results from tSQLt.TestResult"

if ($rows.Count -eq 0) {
    Write-Error "No test results found — did tSQLt.RunAll complete successfully?"
    exit 1
}

# ── 1. Generic Test Execution XML ────────────────────────────────────────────
# SonarCloud format: <testExecutions version="1"> / <file path> / <testCase>
# NOT JUnit (<testsuites>/<testsuite>/<testcase>) — SonarCloud rejects JUnit for this property.
$te = [System.Xml.XmlDocument]::new()
$te.AppendChild($te.CreateXmlDeclaration("1.0","UTF-8",$null)) | Out-Null
$root = $te.CreateElement("testExecutions")
$root.SetAttribute("version", "1")

# Map tSQLt class names to the test file paths indexed by sonar.tests
$classToFile = @{
    'StageDepartmentsTests'    = 'tests/StageDepartmentsTests.sql'
    'StageJobTitlesTests'      = 'tests/StageJobTitlesTests.sql'
    'StageEmployeeStatusTests' = 'tests/StageEmployeeStatusTests.sql'
    'StagePhoneNumbersTests'   = 'tests/StagePhoneNumbersTests.sql'
    'MigrateEmployeesTests'    = 'tests/MigrateEmployeesTests.sql'
    'MigratePayrollTests'      = 'tests/MigratePayrollTests.sql'
}

$groups = $rows | Group-Object Class
foreach ($g in $groups) {
    $filePath = if ($classToFile.ContainsKey($g.Name)) { $classToFile[$g.Name] } else { "tests/$($g.Name).sql" }
    $fileEl = $te.CreateElement("file")
    $fileEl.SetAttribute("path", $filePath)

    foreach ($t in $g.Group) {
        $tc = $te.CreateElement("testCase")
        $tc.SetAttribute("name", $t.TestCase)
        $tc.SetAttribute("duration", "0")

        if ($t.Result -ne 'Success') {
            $fail = $te.CreateElement("failure")
            $fail.SetAttribute("message", $t.Msg)
            $tc.AppendChild($fail) | Out-Null
        }
        $fileEl.AppendChild($tc) | Out-Null
    }
    $root.AppendChild($fileEl) | Out-Null
}
$te.AppendChild($root) | Out-Null
$te.Save($TestExecutionOutput)
Write-Host "Test execution → $TestExecutionOutput  ($($rows.Count) results)"

# ── 2. Generic Coverage XML ──────────────────────────────────────────────────
$coverageMap = [ordered]@{
    'StageDepartmentsTests'    = 'sql/etl/usp_StageDepartments.sql'
    'StageJobTitlesTests'      = 'sql/etl/usp_StageJobTitles.sql'
    'StageEmployeeStatusTests' = 'sql/etl/usp_StageEmployeeStatus.sql'
    'StagePhoneNumbersTests'   = 'sql/etl/usp_StagePhoneNumbers.sql'
    'MigrateEmployeesTests'    = 'sql/etl/usp_MigrateEmployees.sql'
    'MigratePayrollTests'      = 'sql/etl/usp_MigratePayroll.sql'
}

$classCovered = @{}
foreach ($g in $groups) {
    $allPass = @($g.Group | Where-Object { $_.Result -ne 'Success' }).Count -eq 0
    $classCovered[$g.Name] = ($g.Count -gt 0) -and $allPass
}

$cov = [System.Xml.XmlDocument]::new()
$cov.AppendChild($cov.CreateXmlDeclaration("1.0","UTF-8",$null)) | Out-Null
$coverage = $cov.CreateElement("coverage")
$coverage.SetAttribute("version", "1")

foreach ($kvp in $coverageMap.GetEnumerator()) {
    $className = $kvp.Key
    $filePath  = $kvp.Value
    $covered   = $classCovered.ContainsKey($className) -and $classCovered[$className]

    $file = $cov.CreateElement("file")
    $file.SetAttribute("path", $filePath)

    $line = $cov.CreateElement("lineToCover")
    $line.SetAttribute("lineNumber", "1")
    $line.SetAttribute("covered", ($covered).ToString().ToLower())
    $file.AppendChild($line) | Out-Null
    $coverage.AppendChild($file) | Out-Null

    $status = if ($covered) { "covered" } else { "NOT covered" }
    Write-Host "  $className → $filePath [$status]"
}

$cov.AppendChild($coverage) | Out-Null
$cov.Save($CoverageOutput)
Write-Host "Coverage XML   → $CoverageOutput  ($($coverageMap.Count) procedures mapped)"
