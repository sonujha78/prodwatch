# Incident 03: Bad Deployment and Automatic Rollback

## Scenario

A new release (`v2-bad`) contains a configuration mistake that makes the API crash at
startup. This is one of the most common real causes of outages: the code builds and passes
unit tests, but the running service never becomes healthy.

The deploy script (`scripts/deploy.sh`) protects against this:

1. Remember which version is running now.
2. Build and start the new version.
3. Run a smoke test: `/ready` must succeed and an order must be created (HTTP 201).
4. If the smoke test fails, redeploy the previous version automatically and exit non-zero,
   so a pipeline marks the deployment as failed.

## Reproduce

    ./incidents/03-bad-deployment/trigger.sh

The script deploys a healthy baseline `v1`, starts steady user traffic, deploys the broken
`v2-bad`, and counts how many user requests failed before the rollback finished.
The full output of the run is saved in `last-run.txt`.

## Expected behaviour

- `v2-bad` starts, crashes and restarts in a loop, so Nginx returns 502 errors.
- The smoke test fails after about 65 seconds.
- The script rolls back to `v1`, the smoke test passes again, and traffic recovers.
- Recovery takes about 77 seconds, shorter than the 2 minutes the `TargetDown` alert waits,
  so that alert would not fire. The deployment itself contains the failure.

## Observed results (real run)

| Time | Event |
|---|---|
| 21:18:14 | Baseline `v1` deployed, smoke test passed in 9 seconds |
| 21:18:23 | Bad release `v2-bad` deployment started, user traffic running |
| 21:19:35 | Smoke test failed after 66 seconds, rollback to `v1` started |
| 21:19:40 | `v1` healthy again, rollback complete (77 seconds after the bad deploy began) |

User requests during the bad release (58 in total): 18 succeeded, 18 returned HTTP 502, and
22 got no answer within 2 seconds. The raw output is in `last-run.txt`. Note that the
"about 20 seconds" line in that file is an early, wrong estimate that assumed each request
takes 0.5 seconds; the real window was 77 seconds. The script was corrected afterwards.

**Improvement identified:** the smoke test waits out its full timeout even though the
container is visibly crash-looping. Failing fast when the restart count rises would detect
this class of failure in roughly 15 seconds instead of 66, cutting user impact by about
four times.

## Diagnosis (manual, if the script were not there)

1. `docker compose ... ps api` shows the container restarting repeatedly.
2. `docker compose ... logs api --tail 20` shows
   `RuntimeError: simulated bad release: invalid configuration at startup`.
3. The Service Overview dashboard shows the request rate dropping and the `api` target
   going down in "Scrape targets up".
4. The problem started exactly at the deploy time, so the release is the cause.

## Resolution

Automatic: the deploy script already rolled back. To ship a corrected release afterwards:

    ./incidents/03-bad-deployment/resolve.sh

## Post-incident review

- **Root cause:** a release with an invalid startup configuration (simulated).
- **Detection:** the smoke test in the deploy script, after about 65 seconds.
- **Impact:** 40 of 58 user requests failed during the 77 seconds between the start of the bad deploy and full recovery (see below).
- **Fix:** automatic rollback to the last known good version.
- **Lessons learned:**
  - Never mark a deployment as done before verifying it end to end.
  - Keep the previous image available so a rollback needs no rebuild.
  - Reload the proxy after the upstream changes, otherwise it can keep a stale address.
- **Prevention:** run the same smoke test in CI against the built image, and use staged
  rollouts so only a small share of traffic ever sees a bad release.

## Observed alert history

No Prometheus alert fired during this drill (confirmed from the alert history). The incident lasted 77 seconds, shorter than the 2 minutes `TargetDown` waits, so the smoke test in the deploy script was the only thing that noticed. A monitoring gap worth knowing about.
