# PostgreSQL Connections High

**Alert:** `PostgresConnectionsHigh`  |  **Severity:** warning

## Impact

Connections are above 80% of `max_connections`. New connections may be refused and the API returns 500 errors.

## Diagnosis

1. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec -T postgres psql -U prodwatch -d prodwatch -c "SELECT state, count(*) FROM pg_stat_activity GROUP BY 1"`.
2. Look for many `idle in transaction` sessions, which hold connections without working.
3. Check `DB_POOL_MAX` multiplied by the number of API replicas.
4. Find which client holds the most connections: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec -T postgres psql -U prodwatch -d prodwatch -c "SELECT client_addr, state, count(*) FROM pg_stat_activity GROUP BY 1,2 ORDER BY 3 DESC"`. One address holding most of them is the culprit.

## Resolution

1. End stuck sessions: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec -T postgres psql -U prodwatch -d prodwatch -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE state='idle in transaction'"`.
2. Lower the API pool size or raise the PgBouncer `DEFAULT_POOL_SIZE` carefully.

## Prevention

- Always route through PgBouncer.
- Set `idle_in_transaction_session_timeout` on the database.

Run the commands from the repository root.
