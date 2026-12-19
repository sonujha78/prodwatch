#!/usr/bin/env bash
# Incident 01: slow responses after a bad release (simulated with fault injection)
set -euo pipefail
cd "$(dirname "$0")/../.."
C="docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml"

echo "[1/2] Injecting 800 ms of latency into the API (simulates a bad release)"
FAULT_LATENCY_MS=800 $C up -d api
sleep 10

echo "[2/2] Sending steady traffic for about 8 minutes"
for i in $(seq 1 2000); do
  curl -s -o /dev/null localhost:8080/orders &
  sleep 0.25
done
wait
echo "Done. Watch http://localhost:9090/alerts and the Grafana Service Overview dashboard."
