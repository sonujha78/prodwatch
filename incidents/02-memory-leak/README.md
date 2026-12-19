# Incident 02: API Memory Leak

## Scenario

A release introduces a leak: every request keeps 128 KB that is never freed. Memory climbs
steadily, the alert fires, and once the 256 MB container limit is reached Docker OOM-kills
the container and restarts it. The leak then repeats, producing a sawtooth memory graph.

## Reproduce

    ./incidents/02-memory-leak/trigger.sh

## Expected detection

- Grafana, Service Overview: the "Service memory (RSS)" line for `api` climbs steadily.
- Prometheus: `ApiMemoryHigh` goes pending after memory passes 150 MB, then firing after one minute.
- Later the container is OOM-killed and restarts, and memory drops back, then climbs again.

## Diagnosis

1. The memory graph rises in a straight line instead of levelling off: a leak, not load.
2. `docker inspect --format '{{.State.OOMKilled}} restarts={{.RestartCount}}' prodwatch-api-1`
   shows OOM kills and restarts.
3. Request rate is normal, so memory growth per request is the problem.
4. Growth began right after the release, pointing at the release as the cause.

## Resolution

    ./incidents/02-memory-leak/resolve.sh

This recreates the API without the leak, which is equivalent to rolling back the release.
A permanent fix means finding the leak in code (for example with `tracemalloc`).

## Post-incident review

- **Root cause:** a release kept a reference to a buffer on every request (simulated).
- **Detection:** `ApiMemoryHigh` alert, before the container hit its limit.
- **Impact:** repeated OOM kills drop in-flight requests until the rollback.
- **Fix:** rollback, then fix the leak in code.
- **Prevention:** memory limits on every container, early alerting on growth, and soak
  tests before release.
- **Timeline:** fill in the real times from your run.
