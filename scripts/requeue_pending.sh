#!/usr/bin/env bash
# Re-queue orders that were saved but never processed (for example during a Redis outage).
# A duplicate job is harmless: the worker's update gives the same result when run twice.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . deploy/.env; set +a
C="docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml"
AGE="${AGE_SECONDS:-30}"

ids=$($C exec -T postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc \
  "SELECT id FROM orders WHERE status='pending' AND created_at < now() - interval '${AGE} seconds'")
n=0
for id in $ids; do
  $C exec -T redis redis-cli RPUSH jobs "{\"order_id\":\"$id\"}" > /dev/null
  n=$((n + 1))
done
echo "Re-queued $n pending order(s)"
