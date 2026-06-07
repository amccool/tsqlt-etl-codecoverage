<#
.SYNOPSIS
    Converts tSQLt XmlResultFormatter output to SonarCloud-compatible XML reports.

.DESCRIPTION
    Reads tSQLt's XML output and produces:
      1. Generic Test Execution XML  (sonar.testExecutionReportPaths)
      2. Generic Coverage XML        (sonar.coverageReportPaths)

    tSQLt XmlResultFormatter format:
        <testResultSet>
          <test className="ClassName" testCaseName="TestName" result="Success|Failure|Error">
            <failure>message text</failure>   (present only on failure)
          </test>
        </testResultSet>
#>
param(
    [string]$InputXml       = "/reports/tsqlt-raw.xml",
    [string]$JUnitOutput    = "/reports/junit-results.xml",
    [string]$CoverageOutput = "/reports/coverage.xml"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not (Test-Path $InputXml)) {
    Write-Error "tSQLt raw XML not found at '$InputXml'. Did run-tests.sh complete successfully?"
    exit 1
}

[xml]$tsqlt = Get-Content $InputXml -Raw
$tests = @($tsqlt.testResultSet.test)
Write-Host "Loaded $($tests.Count) test results from $InputXml"

# ── 1. Generic Test Execution XML ────────────────────────────────────────────
# SonarCloud: sonar.testExecutionReportPaths
$jUnit = [System.Xml.XmlDocument]::new()
$jUnit.AppendChild($jUnit.CreateXmlDeclaration("1.0","UTF-8",$null)) | Out-Null
$testsuites = $jUnit.CreateElement("testsuites")

$groups = $tests | Group-Object { $_.className }
foreach ($g in $groups) {
    $suite = $jUnit.CreateElement("testsuite")
    $suite.SetAttribute("name", $g.Name)
    $suite.SetAttribute("tests", $g.Count)
    $failCount = ($g.Group | Where-Object { $_.result -ne 'Success' }).Count
    $suite.SetAttribute("failures", $failCount)
    $suite.SetAttribute("errors", 0)
    $suite.SetAttribute("time", "0")

    foreach ($t in $g.Group) {
        $tc = $jUnit.CreateElement("testcase")
        $tc.SetAttribute("name", $t.testCaseName)
        $tc.SetAttribute("classname", $g.Name)
        $tc.SetAttribute("time", "0")

        if ($t.result -ne 'Success') {
            $msg = if ($null -ne $t.failure) { $t.failure.InnerText } else { $t.result }
            $fail = $jUnit.CreateElement("failure")
            $fail.SetAttribute("message", $msg)
            $fail.SetAttribute("type", "FAILURE")
            $tc.AppendChild($fail) | Out-Null
        }
        $suite.AppendChild($tc) | Out-Null
    }
    $testsuites.AppendChild($suite) | Out-Null
}
$jUnit.AppendChild($testsuites) | Out-Null
$jUnit.Save($JUnitOutput)
Write-Host "JUnit results  → $JUnitOutput"

# ── 2. Generic Coverage XML ──────────────────────────────────────────────────
# SonarCloud: sonar.coverageReportPaths
# Maps each tSQLt test class to the ETL stored-procedure file it exercises.
# A procedure is "covered" when its test class ran at least one test and all passed.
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
    $allPass = ($g.Group | Where-Object { $_.result -ne 'Success' }).Count -eq 0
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
