#!/usr/bin/env bash
# Resolve incident 05: make sure Redis is running and re-queue any order still pending.
set -euo pipefail
cd "$(dirname "$0")/../.."
docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d redis
sleep 10
AGE_SECONDS=5 ./scripts/requeue_pending.sh
