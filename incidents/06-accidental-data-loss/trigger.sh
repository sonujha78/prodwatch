#!/usr/bin/env bash
# Incident 06: every order is deleted by accident; recover from the latest backup.
# WARNING: this deletes all orders in the prodwatch database and restores them from backup.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="incidents/06-accidental-data-loss/last-run.txt"
C="docker compose -f deploy/docker-compose.yml"
set -a; . deploy/.env; set +a

cnt() { $C exec -T postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "SELECT count(*) FROM orders"; }

run() {
  local at_backup before_disaster after_delete after_restore t0 i
  echo "== Incident 06: accidental data deletion and recovery from backup =="
  echo
  echo "[1/5] Taking a backup (this is the recovery point)"
  ./scripts/backup.sh
  BK="$(ls -1t backups/prodwatch-*.sql.gz | head -1)"
  at_backup=$(cnt)
  echo "Orders in the backup: $at_backup"

  echo
  echo "[2/5] 10 more orders arrive after the backup"
  for i in $(seq 1 10); do
    curl -s -o /dev/null -X POST localhost:8080/orders -H 'Content-Type: application/json' \
      -d '{"item":"after-backup","quantity":1}'
  done
  before_disaster=$(cnt)
  echo "Orders just before the disaster: $before_disaster"

  echo
  echo "[3/5] Disaster: someone runs DELETE FROM orders without a WHERE clause"
  $C exec -T postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "DELETE FROM orders" > /dev/null
  after_delete=$(cnt)
  echo "Orders after the accident: $after_delete"
  echo "What users see from GET /orders: $(curl -s -m 5 localhost:8080/orders)"

  echo
  echo "[4/5] Recovery: restore from $BK"
  t0=$SECONDS
  FORCE=1 ./scripts/restore.sh "$BK" --live

  echo
  echo "[5/5] Result"
  after_restore=$(cnt)
  echo "Orders after the restore: $after_restore"
  echo "Recovery time (RTO): $((SECONDS - t0)) seconds, from the start of the restore until the API was ready"
  echo "Orders lost since the last backup (RPO): $((before_disaster - after_restore))"
  echo "Orders recovered: $after_restore of $before_disaster"
  echo "API status: $(curl -s -m 5 localhost:8080/ready)"
}

run 2>&1 | tee "$OUT"
