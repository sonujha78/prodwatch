# API High Latency

**Alert:** `ApiHighLatency`  |  **Severity:** warning

## Impact

p95 latency is above 500 ms. The service works but feels slow.

## Diagnosis

1. Service Overview dashboard: compare the p95 panel with the request rate panel.
2. Check the Postgres connections and cache hit ratio panels.
3. `docker stats --no-stream` for CPU or memory pressure.
4. Did latency jump right after a deploy? Compare against the deploy time.

## Resolution

1. If caused by a deploy, roll back.
2. If the cache hit ratio dropped, see the cache runbook.
3. If connections are saturated, see the connections runbook.
4. If CPU is saturated, reduce load or add replicas.

## Prevention

- Load test with k6 before releases.
- Add indexes for slow queries and set query timeouts.

Run the commands from the repository root.
