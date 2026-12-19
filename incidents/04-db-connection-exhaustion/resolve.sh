#!/usr/bin/env bash
# Resolve incident 04: stop the misbehaving client so its connections are released.
set -euo pipefail
cd "$(dirname "$0")/../.."
set -a; . deploy/.env; set +a
docker rm -f prodwatch-rogue-clients
sleep 3
docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec -T postgres \
  psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc \
  "SELECT count(*) || ' of ' || current_setting('max_connections') || ' connections in use' FROM pg_stat_activity"
echo "Connections released. The alert resolves after the next evaluation."
