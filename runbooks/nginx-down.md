# Nginx Down

**Alert:** `NginxDown`  |  **Severity:** critical

## Impact

The edge proxy is not responding, so users cannot reach the service at all.

## Diagnosis

1. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml ps nginx` and `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs nginx --tail 50`.
2. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec nginx nginx -t` to validate the configuration.
3. `sudo ss -ltnp | grep 8080` to check whether another process holds the port.

## Resolution

1. Fix the configuration error shown by `nginx -t`, then `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d nginx`.
2. If the port is taken, stop the other process or change the published port in the compose file.

## Prevention

- Validate config in CI before deploying.
- Run a synthetic probe from outside the proxy.

Run the commands from the repository root.
