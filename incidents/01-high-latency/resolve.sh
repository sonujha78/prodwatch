#!/usr/bin/env bash
# Resolve incident 01 by removing the fault (equivalent to rolling back the bad release)
set -euo pipefail
cd "$(dirname "$0")/../.."
docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d api
echo "Fault removed. Latency should return to normal within a few minutes."
