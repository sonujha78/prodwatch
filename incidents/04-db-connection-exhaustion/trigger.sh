#!/usr/bin/env bash
# Incident 04: a misbehaving client holds most of PostgreSQL's connections open.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="incidents/04-db-connection-exhaustion/last-run.txt"
C="docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml"
set -a; . deploy/.env; set +a
ROGUE="${ROGUE:-92}"
DURATION="${DURATION:-420}"

pgstat() {
  $C exec -T postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc \
    "SELECT count(*) || ' of ' || current_setting('max_connections') || ' connections in use' FROM pg_stat_activity"
}

run() {
  local tmp start
  echo "== Incident 04: PostgreSQL connection exhaustion =="
  echo "Baseline: $(pgstat)"
  docker rm -f prodwatch-rogue-clients > /dev/null 2>&1 || true

  echo
  echo "[1/3] Starting a misbehaving client that holds $ROGUE connections open"
  docker run -d --name prodwatch-rogue-clients --network prodwatch_backend --memory 512m \
    -e PGPASSWORD="$POSTGRES_PASSWORD" postgres:16-alpine sh -c \
    "for i in \$(seq 1 $ROGUE); do psql -h postgres -U $POSTGRES_USER -d $POSTGRES_DB -qAt -c 'select pg_sleep(1800)' > /dev/null 2>&1 & done; wait" > /dev/null
  sleep 10
  echo "Now: $(pgstat)"

  echo
  echo "[2/3] Sending user traffic for $DURATION seconds (alert needs 5 minutes above 80%)"
  tmp="$(mktemp)"
  start=$SECONDS
  while [ $((SECONDS - start)) -lt "$DURATION" ]; do
    ( curl -s -o /dev/null -m 5 -w '%{http_code} %{time_total}\n' localhost:8080/orders >> "$tmp" ) &
    ( curl -s -o /dev/null -m 5 -w '%{http_code} %{time_total}\n' -X POST localhost:8080/orders \
        -H 'Content-Type: application/json' -d '{"item":"load","quantity":1}' >> "$tmp" ) &
    sleep 1
    if [ $(( (SECONDS - start) % 60 )) -eq 0 ]; then echo "  t+$((SECONDS - start))s: $(pgstat)"; fi
  done
  wait

  echo
  echo "[3/3] Results"
  echo "User requests during the incident:"
  awk '{c[$1]++; t+=$2; if ($2 > m) m = $2; n++}
       END {for (k in c) printf "  %d x HTTP %s\n", c[k], k;
            printf "  total=%d  average=%.3fs  slowest=%.3fs\n", n, t/n, m}' "$tmp"
  rm -f "$tmp"

  echo
  echo "Alert state in Prometheus:"
  python3 - << 'PY'
import json, urllib.parse, urllib.request
q = 'ALERTS{alertname=~"PostgresConnectionsHigh|ApiHighErrorRate|ApiHighLatency"}'
url = "http://localhost:9090/api/v1/query?query=" + urllib.parse.quote(q)
res = json.load(urllib.request.urlopen(url))["data"]["result"]
for r in res:
    print("  ", r["metric"]["alertname"], r["metric"]["alertstate"])
if not res:
    print("   (no alerts firing or pending)")
PY
  echo
  echo "Connections still held: $(pgstat)"
  echo "Run ./incidents/04-db-connection-exhaustion/resolve.sh to release them."
}

run 2>&1 | tee "$OUT"
