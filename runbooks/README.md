# Runbooks

One runbook per alert. Each alert links here through its `runbook_url` annotation.

| Alert | Severity | Runbook |
|---|---|---|
| `TargetDown` | critical | [Target Down](target-down.md) |
| `PostgresDown` | critical | [PostgreSQL Down](postgres-down.md) |
| `RedisDown` | critical | [Redis Down](redis-down.md) |
| `NginxDown` | critical | [Nginx Down](nginx-down.md) |
| `ApiHighErrorRate` | critical | [API High Error Rate](api-high-error-rate.md) |
| `ApiHighLatency` | warning | [API High Latency](api-high-latency.md) |
| `CacheHitRatioLow` | warning | [Cache Hit Ratio Low](cache-hit-ratio-low.md) |
| `WorkerJobsFailing` | warning | [Worker Jobs Failing](worker-jobs-failing.md) |
| `WorkerReconnecting` | warning | [Worker Reconnecting](worker-reconnecting.md) |
| `PostgresConnectionsHigh` | warning | [PostgreSQL Connections High](postgres-connections-high.md) |
| `HostDiskUsageHigh` | warning | [Host Disk Usage High](host-disk-usage-high.md) |
| `HostCpuHigh` | warning | [Host CPU High](host-cpu-high.md) |
| `HostMemoryHigh` | warning | [Host Memory High](host-memory-high.md) |
| `ApiMemoryHigh` | warning | [API Memory High](api-memory-high.md) |
| (deployment) | n/a | [Bad Deployment](bad-deployment.md) |
| (data loss) | n/a | [Restore from Backup](restore-from-backup.md) |
| (drift) | n/a | [Configuration Drift](config-drift.md) |
