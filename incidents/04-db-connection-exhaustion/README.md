# Incident 04: PostgreSQL Connection Exhaustion

## Scenario

A misbehaving client (for example a service with a connection leak) opens connections to
PostgreSQL and never closes them. PostgreSQL allows 100 connections. As the count nears the
limit, new connections are refused with `too many clients already`.

The API reaches PostgreSQL through PgBouncer, which keeps a small pool of server connections.
That limits what the API itself can consume, but it cannot stop another client that connects
directly and hoards connections.

## Reproduce

    ./incidents/04-db-connection-exhaustion/trigger.sh

The script starts a container that holds 92 connections open, sends user traffic for 7 minutes,
prints connection counts every minute and records how user requests behaved.
The full output is saved in `last-run.txt`.

## Observed results (real run)

- Baseline: 7 of 100 connections. With the misbehaving client: 99, then 100 of 100 for the rest of the run.
- `PostgresConnectionsHigh` fired after the 5 minute wait.
- 830 user requests during the incident: all succeeded (415 x HTTP 200, 415 x HTTP 201),
  average 0.011 s, slowest 0.035 s. The p95 latency panel rose only from about 5 ms to about 23 ms.
- Probable reason users were unaffected: PgBouncer already held open server connections for the
  API's pool. If PgBouncer had needed a new connection (for example after a restart) it would
  likely have failed. This was not tested.
- **Finding:** stopping the misbehaving client did not free its connections right away. The
  count was still 100 of 100 straight after the client was stopped, and Grafana still showed
  about 93 connections several minutes later. The sessions were in the middle of a long query,
  and PostgreSQL only notices a vanished client when it next talks to it. When
  `pg_terminate_backend` was run later it found 0 sessions left (7 of 100 in use), so they had
  been released on their own after a delay that was not measured. `resolve.sh` originally
  printed a wrong "connections released" message. It now shows the real count before and after,
  and terminates leftover sessions explicitly.

## Diagnosis

1. The connections panel shows one state growing (`active`) while request rate is normal.
2. Group connections by client to find the culprit:
   `SELECT client_addr, state, count(*) FROM pg_stat_activity GROUP BY 1,2 ORDER BY 3 DESC;`
3. One address holding most connections, and it is not PgBouncer: that client is the cause.

## Resolution

    ./incidents/04-db-connection-exhaustion/resolve.sh

Stop the client, then end its leftover sessions with `pg_terminate_backend(pid)`.
Verify the connection count really dropped.

## Post-incident review

- **Root cause:** a client holding connections open (simulated).
- **Detection:** `PostgresConnectionsHigh` alert and the connections panel.
- **Impact:** none for users in this drill, thanks to PgBouncer's already open pool.
- **Lesson learned:** stopping a bad client is not enough. Always verify that connections were
  released, and terminate leftover sessions explicitly.
- **Prevention:** route every client through PgBouncer, set per-role connection limits
  (`ALTER ROLE ... CONNECTION LIMIT`), set `idle_in_transaction_session_timeout` and
  `statement_timeout`, and keep alerting at 80% so there is time to act.
