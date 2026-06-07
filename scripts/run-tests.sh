#!/bin/bash
set -uo pipefail

SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
SERVER="${SQL_SERVER:-sqlserver}"
PASS="${SA_PASSWORD}"

echo "==> Running tSQLt test suite..."

# Run all tests (|| true: tSQLt uses RAISERROR for progress output, exits sqlcmd 1 even on all-pass)
"$SQLCMD" \
    -S "${SERVER},1433" \
    -U sa \
    -P "${PASS}" \
    -d HRMigration \
    -Q "EXEC tSQLt.RunAll;" \
    -No || true

echo ""
FAILURES=$("$SQLCMD" \
    -S "${SERVER},1433" \
    -U sa \
    -P "${PASS}" \
    -d HRMigration \
    -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM tSQLt.TestResult WHERE Result <> 'Success';" \
    -h -1 -W -No | tr -d ' \r\n')

echo "==> Failed tests: ${FAILURES}"
# XML report generation is handled by the report-gen container via SqlClient (see convert-results.ps1)
exit "${FAILURES}"
