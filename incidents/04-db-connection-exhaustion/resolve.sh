#!/usr/bin/env bash
# Resolve incident 04: stop the misbehaving client, then terminate the sessions it left behind.
set -euo pipefail
cd "$(dirname "$0")/../.."
set -a; . deploy/.env; set +a
C="docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml"
psqlc() { $C exec -T postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -tAc "$1"; }
count() { psqlc "SELECT count(*) || ' of ' || current_setting('max_connections') || ' connections in use' FROM pg_stat_activity"; }

echo "Before: $(count)"
docker rm -f prodwatch-rogue-clients > /dev/null 2>&1 || true
sleep 3
echo "After stopping the client: $(count)  (its sessions are still running a long query)"
echo "Terminating the leftover sessions"
psqlc "SELECT count(pg_terminate_backend(pid)) FROM pg_stat_activity WHERE query LIKE 'select pg_sleep%' AND pid <> pg_backend_pid()"
sleep 3
echo "After terminating them: $(count)"
