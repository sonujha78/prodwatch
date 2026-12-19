# Worker Reconnecting

**Alert:** `WorkerReconnecting`  |  **Severity:** warning

## Impact

The worker lost its connection to a dependency (`target` label shows redis or postgres) and is retrying. Jobs are delayed.

## Diagnosis

1. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs worker --tail 50` to see which dependency fails.
2. Check for matching RedisDown or PostgresDown alerts.
3. DNS errors like `name resolution` usually mean the dependency container is stopped.

## Resolution

1. Restore the dependency; the worker reconnects automatically within seconds.
2. No worker restart should be needed.

## Prevention

- Keep the reconnect logic and its counter metric.
- Alert on the dependency, not only on the worker.

Run the commands from the repository root.
