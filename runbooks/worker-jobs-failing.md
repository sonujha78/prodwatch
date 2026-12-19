# Worker Jobs Failing

**Alert:** `WorkerJobsFailing`  |  **Severity:** warning

## Impact

Background jobs fail, so orders stay in the pending state.

## Diagnosis

1. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs worker --tail 100 | grep ERROR`.
2. Check the database: `curl -s localhost:8080/ready`.
3. Queue depth: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec redis redis-cli LLEN jobs`.

## Resolution

1. Fix the underlying error, most often a database or data problem.
2. Restart the worker: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d --force-recreate worker`.
3. Re-queue failed orders (see the Redis Down runbook).

## Prevention

- Retries with a dead-letter queue.
- Alert on queue depth growth.

Run the commands from the repository root.
