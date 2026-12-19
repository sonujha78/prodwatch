# Incident 04: PostgreSQL Connection Exhaustion

## Scenario

A misbehaving client (for example a service with a connection leak) opens connections to
PostgreSQL and never closes them. PostgreSQL allows 100 connections. As the count
approaches the limit, new connections are refused with `too many clients already`, and
anything that needs a fresh connection starts to fail or stall.

In this architecture the API reaches PostgreSQL through PgBouncer, which keeps a small
pool of server connections. That limits how much damage the API itself can do, but it
cannot protect against another client that connects directly and hoards connections.

## Reproduce

    ./incidents/04-db-connection-exhaustion/trigger.sh

The script starts a container that holds 92 connections open, sends user traffic for 7
minutes, prints connection counts every minute, and records how user requests behaved.
The full output is saved in `last-run.txt`.

## Expected detection

- Grafana, Service Overview, "Postgres connections by state": the total climbs toward the
  `max_connections` line.
- Prometheus: `PostgresConnectionsHigh` (above 80% of the limit) goes pending, then firing
  after 5 minutes.
- Depending on how close to the limit the connections get, the API may also show higher
  latency or errors, which can trigger `ApiHighLatency` or `ApiHighErrorRate`.

## Diagnosis

1. The connections panel shows one state growing (here, `active`) while request rate is normal.
2. Group connections by client address to find the culprit:
   `SELECT client_addr, state, count(*) FROM pg_stat_activity GROUP BY 1,2 ORDER BY 3 DESC;`
3. One address holding most connections, and it is not PgBouncer: that client is the cause.

## Resolution

    ./incidents/04-db-connection-exhaustion/resolve.sh

This stops the misbehaving client. During a real incident you could also end its sessions
immediately with `pg_terminate_backend(pid)` while the owning team fixes the leak.

## Post-incident review

- **Root cause:** a client holding connections open (simulated).
- **Detection:** `PostgresConnectionsHigh` alert and the connections panel.
- **Impact and timeline:** see `last-run.txt` for the real figures from the run.
- **Prevention:** route every client through PgBouncer, set per-role connection limits
  (`ALTER ROLE ... CONNECTION LIMIT`), set `idle_in_transaction_session_timeout`, and keep
  alerting at 80% so there is time to act before the limit is hit.
