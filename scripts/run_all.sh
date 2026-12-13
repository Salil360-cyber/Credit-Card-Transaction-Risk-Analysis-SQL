#!/usr/bin/env bash
# Runs every SQL file in order against a fresh PostgreSQL database.
# Usage (from the repository root):  bash scripts/run_all.sh
# Optional: PGHOST, PGPORT, PGUSER, PGPASSWORD, DB_NAME (default cc_risk_analysis)
set -euo pipefail
DB_NAME="${DB_NAME:-cc_risk_analysis}"
psql -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS ${DB_NAME}" -c "CREATE DATABASE ${DB_NAME}"
for f in sql/0[1-8]_*.sql; do
  echo "=== ${f}"
  psql -d "${DB_NAME}" -v ON_ERROR_STOP=1 -f "${f}"
done
