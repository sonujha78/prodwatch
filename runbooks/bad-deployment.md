# Bad Deployment

**Trigger:** a deployment fails its smoke test, or errors and restarts start right after a deploy.

## Impact

Users see errors (502/503) until the previous version is restored.

## Diagnosis

1. Note the time errors started and compare it with the deploy time.
2. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml ps api`
   (a restarting container means a crash loop).
3. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs api --tail 30`.
4. `docker images prodwatch-api` to list the versions available for rollback.

## Resolution

1. Roll back by deploying the last known good version: `./scripts/deploy.sh <previous-version>`.
   The script runs the smoke test and reloads Nginx for you.
2. Confirm: `curl -s localhost:8080/ready` returns ready.
3. Fix the problem in code, then deploy a new version with `./scripts/deploy.sh <new-version>`.

## Prevention

- Always deploy through `scripts/deploy.sh` so the smoke test and rollback run.
- Keep the previous image tags; do not prune the last known good version.
- Run the smoke test in CI against the built image before it reaches the deploy step.
