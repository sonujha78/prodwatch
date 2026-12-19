# Host Memory High

**Alert:** `HostMemoryHigh`  |  **Severity:** warning

## Impact

Memory above 90%. The kernel may start killing processes (OOM).

## Diagnosis

1. `free -h`.
2. `docker stats --no-stream` sorted by memory.
3. `docker inspect --format '{{.State.OOMKilled}}' <container>` for recent OOM kills.

## Resolution

1. Restart the container with the growing memory use.
2. Set or lower `mem_limit` so one service cannot take everything.
3. Close memory-hungry applications on the host.

## Prevention

- Memory limits on every container.
- Trend memory over days to catch slow leaks.

Run the commands from the repository root.
