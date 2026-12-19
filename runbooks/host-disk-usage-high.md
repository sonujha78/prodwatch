# Host Disk Usage High

**Alert:** `HostDiskUsageHigh`  |  **Severity:** warning

## Impact

A filesystem is above 85% full. At 100%, databases and logs stop writing and services crash.

## Diagnosis

1. `df -h` to find the full filesystem.
2. `docker system df` to see how much space Docker uses.
3. `docker system df -v | head -40` to find the largest volumes and images.

## Resolution

1. Remove unused images: `docker image prune -f`.
2. Remove build cache: `docker builder prune -f`.
3. Reduce Prometheus and Loki retention if their volumes are large.
4. Do not run `docker volume prune` blindly; it can delete database volumes of stopped stacks.

## Prevention

- Container log rotation (`max-size` and `max-file`).
- Retention limits on metrics and logs.
- Alert early at 85%.

Run the commands from the repository root.
