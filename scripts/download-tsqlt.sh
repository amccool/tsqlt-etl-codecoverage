#!/bin/bash
set -e

TSQLT_VERSION="v1.0.8083.3529"
TSQLT_ZIP="/tmp/tSQLt.zip"
TSQLT_DIR="/tmp/tSQLt"
DEST="/reports/tSQLt.class.sql"

if [ -f "${DEST}" ]; then
    echo "tSQLt already downloaded, skipping."
    exit 0
fi

echo "Downloading tSQLt ${TSQLT_VERSION}..."
wget -q "https://github.com/tSQLt-org/tSQLt/releases/download/${TSQLT_VERSION}/tSQLt_${TSQLT_VERSION#v}.zip" \
     -O "${TSQLT_ZIP}"

mkdir -p "${TSQLT_DIR}"
unzip -qo "${TSQLT_ZIP}" -d "${TSQLT_DIR}"
cp "${TSQLT_DIR}/tSQLt.class.sql" "${DEST}"
echo "tSQLt downloaded to ${DEST}"
