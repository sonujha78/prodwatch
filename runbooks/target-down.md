# Target Down

**Alert:** `TargetDown`  |  **Severity:** critical

## Impact

Prometheus cannot scrape a component, so its metrics and every alert built on them are blind. The component itself may also be down.

## Diagnosis

1. Open http://localhost:9090/targets and note which job is DOWN and the error shown.
2. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml ps` to see the container state.
3. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs <service> --tail 50` for startup or crash errors.
4. `docker inspect --format '{{.State.ExitCode}} {{.State.OOMKilled}}' <container>` to check for an out-of-memory kill.

## Resolution

1. Restart the service: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d <service>`.
2. If OOMKilled is true, raise `mem_limit` in the compose file and recreate the service.
3. If the logs show a config error, fix the config and recreate the service.

## Prevention

- Keep healthchecks and `restart: unless-stopped` on every service.
- Set realistic memory limits and alert on container restarts.

Run the commands from the repository root.
