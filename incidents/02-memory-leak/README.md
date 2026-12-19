# Incident 02: API Memory Leak

## Scenario

A release introduces a leak: every request keeps 128 KB that is never freed. Memory climbs
steadily with traffic. The container has a 256 MB memory limit, so a sustained leak puts the
service at risk of being killed and restarted.

## Reproduce

    ./incidents/02-memory-leak/trigger.sh

## Expected detection

- Grafana, Service Overview, "Service memory (RSS)": the `api` line climbs in a straight line.
- Prometheus: `ApiMemoryHigh` goes pending once memory passes 150 MB, then firing after 1 minute.
- Alertmanager delivers the alert to the webhook receiver with the runbook link.

## Observed results (real run)

| Time (local) | Event |
|---|---|
| about 20:16 | Leak enabled, memory starts climbing from about 64 MiB |
| about 20:19 | Memory crosses 150 MiB, alert goes pending |
| 20:21 | `ApiMemoryHigh` firing, delivered to the webhook receiver |
| about 20:25 | Peak of 266 MiB, right at the 256 MiB container limit |
| about 20:29 | Rollback with `resolve.sh`, memory drops back to about 64 MiB |
| 20:30 | `ApiMemoryHigh` resolved |

- Time from the start of the leak to a firing alert: about 5 minutes.
- No OOM kill was recorded in this run. Memory flattened near the limit once the traffic
  script finished. The host has swap enabled, and a Docker `mem_limit` without a swap limit
  lets a container spill into swap, which probably also softened the limit.

![Service memory during the leak](../../docs/images/incident-02-memory-leak.png)

## Diagnosis

1. The memory graph rises in a straight line and does not level off with load: a leak.
2. `worker` and `redis` stay flat, so only the API is affected.
3. Request rate is normal, so memory growth per request is the problem.
4. Growth began right after the release, pointing at the release as the cause.

## Resolution

    ./incidents/02-memory-leak/resolve.sh

This recreates the API without the leak, equivalent to rolling back the release. A permanent
fix means finding the leak in code, for example with `tracemalloc`.

## Post-incident review

- **Root cause:** a release kept a reference to a buffer on every request (simulated).
- **Detection:** `ApiMemoryHigh` alert, about 5 minutes after the leak began and before the
  container reached its limit.
- **Impact:** none for users in this drill. In production a sustained leak would end in
  OOM kills or heavy swapping and slow responses.
- **Fix:** rollback, then fix the leak in code.
- **Lesson learned:** a memory limit alone is not a hard limit when the host has swap.
  Set `memswap_limit` equal to `mem_limit` so a leaking container is killed and restarted
  instead of silently swapping.
- **Prevention:** memory limits on every container, early alerting on growth, and soak tests
  before release.
