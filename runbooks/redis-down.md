# Redis Down

**Alert:** `RedisDown`  |  **Severity:** critical

## Impact

Cache reads fail and the job queue is unavailable. A POST to `/orders` can save the order in PostgreSQL but fail to enqueue the job, leaving it stuck as pending. The worker keeps retrying and does not crash.

## Diagnosis

1. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml ps redis` and `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs redis --tail 50`.
2. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml logs worker --tail 20` should show `redis error, retrying`.
3. List orders stuck in pending: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec -T postgres psql -U prodwatch -d prodwatch -tAc "SELECT id FROM orders WHERE status='pending'"`.

## Resolution

1. Start Redis: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d redis`.
2. Confirm the worker recovered: its logs should stop showing errors.
3. Re-queue stuck orders by pushing each pending id: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec -T redis redis-cli RPUSH jobs '{"order_id":"<id>"}'`.

## Prevention

- Persist or replicate Redis where jobs must not be lost.
- Write the order and the queue message atomically (outbox pattern).

Run the commands from the repository root.
