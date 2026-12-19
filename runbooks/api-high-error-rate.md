# API High Error Rate

**Alert:** `ApiHighErrorRate`  |  **Severity:** critical

## Impact

More than 5% of requests return 5xx. Users see failures.

## Diagnosis

1. Grafana > prodwatch: Logs > Application errors panel.
2. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs api --tail 100`.
3. `curl -s localhost:8080/ready` to see if a dependency is down.
4. Check whether Postgres, Redis or Nginx alerts are also firing; they are usually the root cause.
5. `git log --oneline -5` to see if a recent change lines up with the start of the errors.

## Resolution

1. Fix the failing dependency first.
2. If a recent deploy caused it, roll back to the previous image tag and redeploy.
3. Restart the API if it is wedged: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d --force-recreate api`.

## Prevention

- Smoke test and automatic rollback in the deploy pipeline.
- Canary or staged rollouts.

Run the commands from the repository root.
