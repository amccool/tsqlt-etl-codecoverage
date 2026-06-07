#!/bin/bash
set -e

SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
SERVER="${SQL_SERVER:-sqlserver}"
PASS="${SA_PASSWORD}"
TSQLT_VERSION="v1.0.8083.3529"
TSQLT_CLASS_SQL="/reports/tSQLt.class.sql"

run_sql() {
    "$SQLCMD" -S "${SERVER},1433" -U sa -P "${PASS}" -No "$@"
}

echo "==> Bootstrapping database (CLR, DB creation)..."
run_sql -i /sql/00_bootstrap.sql

echo "==> Creating v1 schema and sample data..."
run_sql -d HRMigration -i /sql/v1/01_schema.sql
run_sql -d HRMigration -i /sql/v1/02_sample_data.sql

echo "==> Creating v2 schema and seed data..."
run_sql -d HRMigration -i /sql/v2/01_schema.sql
run_sql -d HRMigration -i /sql/v2/02_seed_data.sql

echo "==> Creating stg schema..."
run_sql -d HRMigration -i /sql/stg/01_staging_tables.sql

echo "==> Creating etl schema..."
run_sql -d HRMigration -i /sql/etl/00_schema.sql

echo "==> Deploying ETL stored procedures..."
for f in /sql/etl/usp_StageDepartments.sql \
          /sql/etl/usp_StageJobTitles.sql \
          /sql/etl/usp_StageEmployeeStatus.sql \
          /sql/etl/usp_StagePhoneNumbers.sql \
          /sql/etl/usp_MigrateEmployees.sql \
          /sql/etl/usp_MigratePayroll.sql \
          /sql/etl/usp_RunFullMigration.sql; do
    echo "    deploying: $(basename $f)"
    run_sql -d HRMigration -i "$f"
done

echo "==> Downloading tSQLt ${TSQLT_VERSION}..."
if [ ! -f "${TSQLT_CLASS_SQL}" ]; then
    TSQLT_ZIP="/tmp/tSQLt.zip"
    wget -q "https://github.com/tSQLt-org/tSQLt/releases/download/${TSQLT_VERSION}/tSQLt_${TSQLT_VERSION#v}.zip" \
         -O "${TSQLT_ZIP}"
    mkdir -p /tmp/tSQLt
    unzip -qo "${TSQLT_ZIP}" -d /tmp/tSQLt
    cp /tmp/tSQLt/tSQLt.class.sql "${TSQLT_CLASS_SQL}"
    echo "    tSQLt downloaded."
else
    echo "    tSQLt already present, skipping download."
fi

echo "==> Installing tSQLt into HRMigration..."
run_sql -d HRMigration -i "${TSQLT_CLASS_SQL}"

echo "==> Deploying tSQLt test classes..."
for f in /tests/StageDepartmentsTests.sql \
          /tests/StageJobTitlesTests.sql \
          /tests/StageEmployeeStatusTests.sql \
          /tests/StagePhoneNumbersTests.sql \
          /tests/MigrateEmployeesTests.sql \
          /tests/MigratePayrollTests.sql; do
    echo "    deploying: $(basename $f)"
    run_sql -d HRMigration -i "$f"
done

echo "==> DB init complete."
