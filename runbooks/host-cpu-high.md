# Host CPU High

**Alert:** `HostCpuHigh`  |  **Severity:** warning

## Impact

CPU above 85% for 10 minutes. Latency rises and requests may queue.

## Diagnosis

1. `docker stats --no-stream` to find the busy container.
2. `top -o %CPU` for processes outside Docker.
3. Request rate panel: is this a traffic spike or a runaway process?

## Resolution

1. Stop any load generator you started.
2. If traffic is the cause, rely on Nginx rate limiting or add API replicas.
3. If one container is runaway, restart it and investigate the code.

## Prevention

- CPU limits per container.
- Load test to know the capacity.

Run the commands from the repository root.
