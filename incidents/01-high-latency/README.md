# Incident 01: High API Latency

## Scenario

A new release makes every API request about 800 ms slower. Nothing crashes and no errors
are returned, so only latency monitoring catches it. This simulates a slow query, a missing
index or an inefficient code path introduced by a release.

## Reproduce

    ./incidents/01-high-latency/trigger.sh

The script injects 800 ms of latency (`FAULT_LATENCY_MS`) and sends steady traffic.

## Expected detection

- Grafana, Service Overview: the p95 latency panel jumps from a few ms to about 800 ms.
- Prometheus: `ApiHighLatency` goes pending, then firing after about 5 minutes.
- Alertmanager delivers it to the webhook receiver, and the runbook link is in the alert.

## Diagnosis

1. Open Service Overview and note when latency changed. It steps up instantly instead of
   rising slowly, which points to a deploy or config change, not load.
2. Check request rate: unchanged, so this is not a traffic spike.
3. Check CPU and database connections: normal, so it is not resource saturation.
4. Check the cache hit ratio: unchanged, so it is not a cache problem.
5. Compare with the last deploy time: they line up. Root cause is the release.

## Resolution

    ./incidents/01-high-latency/resolve.sh

This redeploys the API without the fault, equivalent to rolling back the release.

## Post-incident review

- **Root cause:** a release added artificial latency to every request (simulated).
- **Detection:** p95 latency alert, about 5 minutes after the change.
- **Impact:** every non-health request about 800 ms slower, no errors.
- **Fix:** rollback to the previous behaviour.
- **Prevention:** load test every release, and add a canary stage that compares latency
  against the previous version before full rollout.
- **Timeline:** fill in the real times from your run (change deployed, alert pending,
  alert firing, rollback, alert resolved).

## Observed alert history

`ApiHighLatency` fired from 17:17 to 17:24 (IST, 19 December), taken from Prometheus's alert history after the run.
