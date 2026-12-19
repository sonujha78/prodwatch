# Redis Down

**Alerts:** `RedisDown` (critical), `OrdersNotQueued` (warning)

## Impact

- Cache reads fail. The API falls back to PostgreSQL, so reads still work but are slower.
- New orders are still saved and the API still returns 201, but their jobs cannot be queued.
  Those orders stay `pending` and are not processed.
- The worker keeps retrying and recovers by itself once Redis is back. It does not crash.

## Diagnosis

1. `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml ps redis`
   and `... logs redis --tail 50`.
2. API logs: `... logs api --tail 50 | grep "could not enqueue"` shows how many orders were affected.
3. Count orders stuck in pending:
   `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml exec -T postgres psql -U prodwatch -d prodwatch -tAc "SELECT count(*) FROM orders WHERE status='pending'"`.

## Resolution

1. Start Redis: `docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml up -d redis`.
2. The worker reconnects on its own. Check its logs stop showing errors.
3. Re-queue the orders saved during the outage: `./scripts/requeue_pending.sh`.
   Duplicate jobs are harmless because the worker's update is idempotent.
4. Confirm the pending count drops to 0.

## Prevention

- Write the order and its queue message atomically (outbox pattern) so nothing depends on two systems.
- Persist or replicate Redis so a restart does not lose queued jobs.
- Alert on enqueue failures (`OrdersNotQueued`), not only on Redis being down.
