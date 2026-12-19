#!/usr/bin/env bash
# Restore a backup.
#   ./scripts/restore.sh <backup.sql.gz>          restore test into a scratch database (live data untouched)
#   ./scripts/restore.sh <backup.sql.gz> --live   replace the LIVE data (asks for confirmation, FORCE=1 skips it)
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . deploy/.env; set +a
FILE="${1:?usage: $0 <backup.sql.gz> [--live]}"
MODE="${2:-}"
[ -f "$FILE" ] || { echo "no such file: $FILE" >&2; exit 1; }
C="docker compose -f deploy/docker-compose.yml"
psqlx() { $C exec -T postgres psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" "$@"; }

if [ "$MODE" != "--live" ]; then
  echo "Restore test into a scratch database (live data is not touched)"
  psqlx -d postgres -qc "DROP DATABASE IF EXISTS restore_test"
  psqlx -d postgres -qc "CREATE DATABASE restore_test"
  gzip -dc "$FILE" | psqlx -d restore_test -q > /dev/null
  echo "Backup contains $(psqlx -d restore_test -tAc 'SELECT count(*) FROM orders') orders"
  psqlx -d postgres -qc "DROP DATABASE restore_test"
  echo "Restore test passed"
  exit 0
fi

if [ "${FORCE:-}" != "1" ]; then
  read -r -p "This REPLACES the live data with $FILE. Type 'yes' to continue: " ans
  [ "$ans" = "yes" ] || { echo "aborted"; exit 1; }
fi

START=$SECONDS
echo "Stopping api and worker"
$C stop api worker > /dev/null
echo "Restoring into the live database"
gzip -dc "$FILE" | psqlx -d "$POSTGRES_DB" -q > /dev/null
echo "Starting api and worker"
$C start api worker > /dev/null
$C exec -T nginx nginx -s reload > /dev/null 2>&1 || true
for i in $(seq 1 20); do
  if curl -sf -m 3 localhost:8080/ready > /dev/null 2>&1; then
    echo "API is ready again $((SECONDS - START)) seconds after the restore started"
    exit 0
  fi
  sleep 2
done
echo "API did not become ready in time" >&2
exit 1
