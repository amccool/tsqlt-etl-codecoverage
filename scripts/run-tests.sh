#!/bin/bash
set -e

SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
SERVER="${SQL_SERVER:-sqlserver}"
PASS="${SA_PASSWORD}"
RAW_XML="/reports/tsqlt-raw.xml"

echo "==> Running tSQLt test suite..."

# Run all tests + emit XmlResultFormatter output.
# Flags: -h -1 suppresses column headers; -W trims trailing spaces; -y 0 = unlimited col width.
"$SQLCMD" \
    -S "${SERVER},1433" \
    -U sa \
    -P "${PASS}" \
    -d HRMigration \
    -Q "SET NOCOUNT ON; EXEC tSQLt.RunAll; EXEC tSQLt.XmlResultFormatter;" \
    -h -1 \
    -W \
    -y 0 \
    -No 2>/dev/null \
  | grep -E "^\s*<" \
  | sed 's/^[[:space:]]*//' \
  > "${RAW_XML}"

echo "==> Raw XML written to ${RAW_XML}"

echo ""
echo "==> Test summary:"
"$SQLCMD" \
    -S "${SERVER},1433" \
    -U sa \
    -P "${PASS}" \
    -d HRMigration \
    -Q "SELECT Class, TestCase, Result, Msg FROM tSQLt.TestResult ORDER BY Class, TestCase;" \
    -No

echo ""
FAILURES=$("$SQLCMD" \
    -S "${SERVER},1433" \
    -U sa \
    -P "${PASS}" \
    -d HRMigration \
    -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM tSQLt.TestResult WHERE Result <> 'Success';" \
    -h -1 -W -No | tr -d ' \r\n')

echo "==> Failed tests: ${FAILURES}"
exit "${FAILURES}"
