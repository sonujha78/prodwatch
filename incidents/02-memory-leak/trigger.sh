#!/usr/bin/env bash
# Incident 02: memory leak in the API, ending in OOM kills (simulated with fault injection)
set -euo pipefail
cd "$(dirname "$0")/../.."
C="docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml"

echo "[1/2] Enabling a 128 KB-per-request leak in the API"
FAULT_MEMORY_LEAK_KB=128 $C up -d api
sleep 10

echo "[2/2] Sending steady traffic for about 8 minutes"
for i in $(seq 1 2000); do
  curl -s -o /dev/null localhost:8080/orders &
  sleep 0.25
done
wait
echo "Done. Watch the Service memory panel and http://localhost:9090/alerts"
