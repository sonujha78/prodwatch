#!/usr/bin/env bash
# Resolve incident 02: redeploy without the leak (equivalent to rolling back the bad release)
set -euo pipefail
cd "$(dirname "$0")/../.."
docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d --force-recreate api
echo "API recreated without the leak. Memory should settle at its normal level."
