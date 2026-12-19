# PostgreSQL Down

**Alert:** `PostgresDown`  |  **Severity:** critical

## Impact

All reads and writes that miss the cache fail. The API returns 500 on database endpoints and `/ready` returns 503.

## Diagnosis

1. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml ps postgres pgbouncer` and check both are healthy.
2. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs postgres --tail 50` for crash or recovery messages.
3. `df -h /` because a full disk is a common cause of Postgres crashes.
4. `curl -s localhost:8080/ready` to confirm the impact on the API.

## Resolution

1. Restart: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d postgres pgbouncer`.
2. If the disk is full, free space first (see the disk usage runbook), then restart.
3. If the data directory is corrupt, restore from the latest backup.
4. Verify recovery: `curl -s localhost:8080/orders` returns data.

## Prevention

- Automated backups with a tested restore.
- Disk usage alert at 85% and connection limits via PgBouncer.

Run the commands from the repository root.
