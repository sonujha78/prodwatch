#!/usr/bin/env bash
# Incident 05: Redis goes down while users keep placing and reading orders.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="incidents/05-redis-failure/last-run.txt"
C="docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml"
set -a; . deploy/.env; set +a
DURATION="${DURATION:-120}"

pending() {
  $C exec -T postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc \
    "SELECT count(*) FROM orders WHERE status='pending'"
}

run() {
  local tmp ids start resp code body id
  echo "== Incident 05: Redis failure =="
  echo "Baseline pending orders: $(pending)"

  echo
  echo "[1/4] Stopping Redis"
  $C stop redis > /dev/null

  echo
  echo "[2/4] Users keep placing and reading orders for $DURATION seconds"
  tmp="$(mktemp)"; ids="$(mktemp)"; start=$SECONDS
  while [ $((SECONDS - start)) -lt "$DURATION" ]; do
    resp=$(curl -s -m 5 -w '\n%{http_code}' -X POST localhost:8080/orders \
      -H 'Content-Type: application/json' -d '{"item":"redis-drill","quantity":1}' || true)
    code=$(echo "$resp" | tail -n1); body=$(echo "$resp" | head -n1)
    echo "POST /orders -> $code" >> "$tmp"
    id=$(echo "$body" | python3 -c "import sys,json; print(json.load(sys.stdin).get('id',''))" 2>/dev/null || true)
    if [ -n "$id" ]; then
      code=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "localhost:8080/orders/$id" || true)
      echo "GET /orders/<id> -> $code" >> "$tmp"
    fi
    sleep 1
  done
  echo "What users saw:"
  sort "$tmp" | uniq -c | sed 's/^/  /'
  rm -f "$tmp" "$ids"
  echo "API log lines 'could not enqueue job': $($C logs api --since 5m 2>&1 | grep -c 'could not enqueue job' || true)"
  echo "Pending orders (saved but not processed): $(pending)"
  echo "Alerts in Prometheus:"
  python3 - << 'PY'
import json, urllib.parse, urllib.request
q = 'ALERTS{alertname=~"RedisDown|OrdersNotQueued|WorkerReconnecting"}'
url = "http://localhost:9090/api/v1/query?query=" + urllib.parse.quote(q)
res = json.load(urllib.request.urlopen(url))["data"]["result"]
for r in res:
    print("  ", r["metric"]["alertname"], r["metric"]["alertstate"])
if not res:
    print("   (none)")
PY

  echo
  echo "[3/4] Starting Redis again"
  $C up -d redis > /dev/null
  sleep 20
  echo "Pending after Redis is back (their jobs were never queued): $(pending)"

  echo
  echo "[4/4] Re-queueing the stuck orders"
  AGE_SECONDS=5 ./scripts/requeue_pending.sh
  sleep 20
  echo "Pending after re-queue and processing: $(pending)"
}

run 2>&1 | tee "$OUT"
