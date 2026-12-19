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

### Observed results (real run)

- Redis was stopped for 120 seconds while a script placed 111 orders and read each one back.
- Every request succeeded: 111 x `POST /orders` returned 201 and 111 x `GET /orders/<id>`
  returned 200. The reads fell back to PostgreSQL. Before the fix, `POST` would have returned an
  error (found by code review, not measured).
- The API logged 111 "could not enqueue job" lines, and 111 orders stayed `pending`.
- Alerts that fired: `OrdersNotQueued`, `RedisDown` and `WorkerReconnecting`.
- After Redis came back the pending count was still 111, so queued work is not recovered
  automatically. `requeue_pending.sh` pushed 111 jobs back.
- The single worker handles about 2 jobs per second (0.5 s of simulated work each), so the
  backlog drained slowly: 43 pending 20 seconds after the re-queue. A second re-queue pushed 23
  duplicates of jobs that were still waiting, which is harmless because the worker's update is
  idempotent. Pending orders once the backlog was gone: 0.

**Improvements identified:** run more than one worker so a backlog drains faster, and make the
re-queue skip orders that are already in the queue.

## Post-incident review

- **Prevention:** write the order and its queue message atomically (outbox pattern), persist or
  replicate Redis, and alert on enqueue failures as well as on Redis being down.
