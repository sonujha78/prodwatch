# Incident 05: Redis Failure

## Scenario

Redis (cache and job queue) goes down while users keep placing and reading orders.

A design flaw found in code review (before the fix, not measured): `POST /orders` saved the
order in PostgreSQL and then pushed a job to Redis. With Redis down the second step failed, so
the user got an error even though the order was stored and its job was never queued. Reading an
order also depended on Redis. This incident drives that failure and shows the fixed behaviour.

## What was fixed

- `POST /orders` still returns 201 when the order is saved. A failed enqueue is logged and
  counted in `jobs_enqueue_failures_total`, and the order stays `pending`.
- `GET /orders/<id>` falls back to PostgreSQL when the cache is down (`cache_errors_total`).
- `scripts/requeue_pending.sh` re-queues orders that were never processed. Duplicate jobs are
  harmless because the worker's update is idempotent.
- New alert `OrdersNotQueued` fires as soon as an enqueue fails.

## Reproduce

    ./incidents/05-redis-failure/trigger.sh

The script stops Redis, drives user traffic for 2 minutes, restarts Redis, re-queues the stuck
orders and prints the pending count at each step. Results are saved in `last-run.txt`.

## Expected detection

- `OrdersNotQueued` fires within about a minute of the first failed enqueue.
- `RedisDown` fires after the 1 minute wait. `WorkerReconnecting` fires too.
- Logs dashboard, "Application errors": `could not enqueue job` and `redis error, retrying`.

## Diagnosis

See `runbooks/redis-down.md`.

## Resolution

Start Redis, let the worker reconnect, then run `./scripts/requeue_pending.sh`.

## Post-incident review

Real figures are in `last-run.txt`.

- **Prevention:** write the order and its queue message atomically (outbox pattern), persist or
  replicate Redis, and alert on enqueue failures as well as on Redis being down.
