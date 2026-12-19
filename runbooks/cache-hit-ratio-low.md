# Cache Hit Ratio Low

**Alert:** `CacheHitRatioLow`  |  **Severity:** warning

## Impact

Most reads fall through to PostgreSQL, raising database load and latency.

## Diagnosis

1. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec redis redis-cli info stats | grep -E 'keyspace|evicted'`.
2. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec redis redis-cli info memory | grep -E 'used_memory_human|maxmemory_human'`.
3. Check whether Redis restarted recently (uptime in `redis-cli info server`).

## Resolution

1. If keys are being evicted, raise `maxmemory` and the container `mem_limit`.
2. If the TTL is too short, raise `CACHE_TTL_SECONDS` on the API.
3. If Redis restarted, the cache is cold and will warm up on its own.

## Prevention

- Size the cache for the working set.
- Warm critical keys after restarts.

Run the commands from the repository root.
