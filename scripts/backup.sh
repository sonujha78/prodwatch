#!/usr/bin/env bash
# Back up the PostgreSQL database to a compressed, verified SQL dump.
# Usage: ./scripts/backup.sh      (keeps the newest KEEP=7 backups in BACKUP_DIR=backups)
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . deploy/.env; set +a
C="docker compose -f deploy/docker-compose.yml"
DIR="${BACKUP_DIR:-backups}"
KEEP="${KEEP:-7}"
mkdir -p "$DIR"
FILE="$DIR/prodwatch-$(date +%Y%m%d-%H%M%S).sql.gz"

if ! $C exec -T postgres pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists --no-owner | gzip > "$FILE"; then
  rm -f "$FILE"
  echo "backup failed" >&2
  exit 1
fi

# Verify: the file is a valid archive and contains the orders data.
gzip -t "$FILE"
if [ "$(gzip -dc "$FILE" | grep -c '^COPY public.orders')" -lt 1 ]; then
  rm -f "$FILE"
  echo "backup verification failed: orders table not found in the dump" >&2
  exit 1
fi

# Retention: keep only the newest KEEP backups.
ls -1t "$DIR"/prodwatch-*.sql.gz | tail -n +"$((KEEP + 1))" | xargs -r rm -f

echo "Backup written: $FILE ($(du -h "$FILE" | cut -f1)), verified"
