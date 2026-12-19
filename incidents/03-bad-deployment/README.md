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
- The smoke test fails after about 45 seconds.
- The script rolls back to `v1`, the smoke test passes again, and traffic recovers.
- Because the rollback completes in about a minute, the `TargetDown` alert (which waits
  2 minutes) does not need to fire. The failure is contained by the deployment itself.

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
- **Detection:** the smoke test in the deploy script, within about 45 seconds.
- **Impact:** see `last-run.txt` for the exact number of failed user requests.
- **Fix:** automatic rollback to the last known good version.
- **Lessons learned:**
  - Never mark a deployment as done before verifying it end to end.
  - Keep the previous image available so a rollback needs no rebuild.
  - Reload the proxy after the upstream changes, otherwise it can keep a stale address.
- **Prevention:** run the same smoke test in CI against the built image, and use staged
  rollouts so only a small share of traffic ever sees a bad release.
