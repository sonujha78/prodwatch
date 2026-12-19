# API Memory High

**Alert:** `ApiMemoryHigh`  |  **Severity:** warning

## Impact

The API process is using more than 150 MB. The container limit is 256 MB. If memory keeps
growing, Docker kills the container (OOM kill) and restarts it, which drops in-flight
requests. A leak usually repeats this cycle.

## Diagnosis

1. Grafana, Service Overview, "Service memory (RSS)" panel: a steady climb that never
   comes back down means a leak. A sawtooth means leak plus repeated OOM kills.
2. `docker inspect --format '{{.State.OOMKilled}} restarts={{.RestartCount}}' prodwatch-api-1` to confirm OOM kills.
3. `docker stats --no-stream prodwatch-api-1` for the live memory against the limit.
4. Check whether the growth started right after a deploy: `git log --oneline -5`.
5. Check whether growth tracks request volume or happens even when idle.

## Resolution

1. Short term: restart the API to release memory: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d --force-recreate api`.
2. Roll back the release that introduced the leak.
3. Find the leak (growing caches, global lists, unclosed connections) with a heap profiler such as `tracemalloc`, and fix it in code.

## Prevention

- Memory limits on every container, so one leak cannot take down the host.
- Alert on memory growth before the limit, as this alert does.
- Soak tests (long load runs) before releases to catch slow leaks.
