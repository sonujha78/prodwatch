#!/usr/bin/env bash
# Incident 03: a bad release is deployed; the deploy script detects it and rolls back automatically.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="incidents/03-bad-deployment/last-run.txt"

run() {
  local tmp loadpid failed total
  echo "== Incident 03: bad deployment with automatic rollback =="
  echo
  echo "[1/3] Deploying a healthy baseline release (v1)"
  ./scripts/deploy.sh v1
  echo
  echo "[2/3] Starting user traffic, then deploying a broken release (v2-bad)"
  tmp="$(mktemp)"
  ( while true; do
      curl -s -o /dev/null -m 2 -w '%{http_code}\n' localhost:8080/orders >> "$tmp" || true
      sleep 0.5
    done ) &
  loadpid=$!
  BAD_RELEASE=1 ./scripts/deploy.sh v2-bad || true
  sleep 3
  kill "$loadpid" 2>/dev/null || true
  wait "$loadpid" 2>/dev/null || true
  echo
  echo "[3/3] Result"
  echo "HTTP status codes seen by users during the bad release:"
  sort "$tmp" | uniq -c
  total=$(wc -l < "$tmp")
  failed=$(grep -vc '^200$' "$tmp" || true)
  echo "Failed requests: $failed of $total (about $((failed / 2)) seconds of user-visible errors)"
  rm -f "$tmp"
  echo
  echo "Version running after the incident:"
  docker inspect --format '{{.Config.Image}}' \
    "$(docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml ps -q api)"
  curl -s localhost:8080/ready; echo
}

run 2>&1 | tee "$OUT"
