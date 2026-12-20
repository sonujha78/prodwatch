# prodwatch

[![CI](https://github.com/sonujha78/prodwatch/actions/workflows/ci.yml/badge.svg)](https://github.com/sonujha78/prodwatch/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-7B42BC?logo=terraform&logoColor=white)
![Ansible](https://img.shields.io/badge/Ansible-EE0000?logo=ansible&logoColor=white)
![Prometheus](https://img.shields.io/badge/Prometheus-E6522C?logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-F46800?logo=grafana&logoColor=white)

**A production-style DevOps platform on one machine: CI/CD, infrastructure as code, full observability, and seven reproducible incident drills with runbooks.**

Most DevOps portfolio projects stop at "I deployed an app with Docker". Real production work starts after that: noticing when something is wrong, finding out why, fixing it safely, and making sure it does not surprise you twice. This project is built around that part of the job. The application is deliberately small. The operations around it are the point.

![Grafana Service Overview dashboard](docs/images/dashboard-overview.png)

> **Honest scope.** This is a learning project that simulates production conditions on a laptop. It is not a production system, and the failures are injected on purpose. Everything in the results tables below was measured in real runs, and the raw output of each run is committed in the repository (`incidents/*/last-run.txt`). Where something was not measured, the text says so.

## Contents

- [Why this project exists](#why-this-project-exists)
- [What it does](#what-it-does)
- [Architecture](#architecture)
- [Tech stack](#tech-stack)
- [Quick start](#quick-start)
- [Repository layout](#repository-layout)
- [Alerts and runbooks](#alerts-and-runbooks)
- [The incident drills](#the-incident-drills)
- [CI/CD and security](#cicd-and-security)
- [Infrastructure as code](#infrastructure-as-code)
- [Lessons learned](#lessons-learned)
- [Design decisions and trade-offs](#design-decisions-and-trade-offs)
- [Known limitations and next steps](#known-limitations-and-next-steps)
- [License](#license)

## Why this project exists

A DevOps engineer is judged less by how fast they can deploy and more by how they behave when production misbehaves. Tutorials rarely teach that, because it is hard to practise on a healthy system.

So this project does the opposite. It builds a small, healthy platform first, then **breaks it in realistic ways** and records what happens:

1. Deploy a small service with a database, a cache, a queue and a reverse proxy.
2. Instrument everything: metrics, logs, dashboards, alerts.
3. Break it on purpose (a bad release, a memory leak, a dead cache, a deleted table).
4. Watch the monitoring catch it, diagnose it from the dashboards and logs, fix it.
5. Write down what happened as a runbook and a post-incident review, with real numbers.

Every drill is a script, so anyone can reproduce it with one command.

## What it does

- **Runs a multi-service application:** Nginx reverse proxy with rate limiting, a FastAPI service, a background worker, PostgreSQL behind PgBouncer, and Redis for caching and as a job queue.
- **Ships with observability built in:** Prometheus metrics, Loki logs, Grafana dashboards, and 16 alert rules routed through Alertmanager.
- **Deploys safely:** a deploy script that smoke-tests every new version and rolls back automatically when the test fails.
- **Is defined as code:** Terraform manages the synthetic probe, Ansible prepares the environment, Docker Compose describes the stack, GitHub Actions builds and scans the images.
- **Recovers from disaster:** verified backups, a tested restore, and measured recovery time.
- **Documents itself:** a runbook for every alert and a review for every incident.

## Architecture

### The system

```mermaid
flowchart LR
  user(["User or curl"])

  subgraph edge["Edge"]
    nginx["Nginx<br/>rate limit 20 req/s per IP<br/>JSON access logs"]
  end

  subgraph app["Application"]
    api["API<br/>FastAPI"]
    worker["Worker<br/>background jobs"]
  end

  subgraph data["Data (internal network, no outside access)"]
    pgb["PgBouncer<br/>connection pool"]
    pg[("PostgreSQL 16")]
    redis[("Redis 7<br/>cache and job queue")]
  end

  user -->|"HTTP port 8080"| nginx
  nginx --> api
  api --> pgb
  worker --> pgb
  pgb --> pg
  api -->|"cache, enqueue jobs"| redis
  worker -->|"take jobs"| redis
```

Step by step:

1. **Nginx** is the only component reachable from outside (port 8080). It applies a rate limit, writes JSON access logs, and hides the `/metrics` endpoint from the outside world.
2. The **API** serves orders. It reads through a cache and writes to the database.
3. **PgBouncer** sits between the services and PostgreSQL and keeps the number of real database connections small and predictable.
4. **PostgreSQL** stores the orders.
5. **Redis** has two jobs: a 30 second cache for order reads, and the queue that carries "process this order" jobs to the worker.
6. The **worker** takes jobs from Redis, simulates half a second of work, marks the order as processed in PostgreSQL, and clears the stale cache entry.
7. The databases and Redis live on an **internal Docker network**, so nothing outside the machine can reach them directly.

### How a request flows

```mermaid
sequenceDiagram
  autonumber
  actor U as User
  participant N as Nginx
  participant A as API
  participant R as Redis
  participant P as PostgreSQL
  participant W as Worker

  U->>N: POST /orders
  N->>A: forward the request
  A->>P: INSERT order with status pending
  A->>R: push a job onto the queue
  A-->>U: 201 Created
  W->>R: take the job
  W->>P: UPDATE status to processed
  W->>R: delete the cached copy of the order

  U->>N: GET /orders/id
  N->>A: forward the request
  A->>R: look in the cache
  alt cache hit
    R-->>A: the order
  else cache miss, or Redis is down
    A->>P: SELECT the order
    A->>R: store it for 30 seconds
  end
  A-->>U: 200 with the order
```

Two behaviours worth knowing. If Redis is down, reads fall back to PostgreSQL, so users still get answers. If Redis is down when an order is created, the order is saved, the API still answers `201`, the failed enqueue is logged and counted, and a script re-queues the stuck order later. [Incident 05](incidents/05-redis-failure/) shows this with real numbers.

### How the system is watched

```mermaid
flowchart LR
  subgraph watched["What is watched"]
    appm["API and worker<br/>/metrics"]
    exps["Exporters<br/>Postgres, Redis, Nginx, host"]
    probe["Blackbox probe<br/>managed by Terraform"]
    logs["Container logs<br/>read from the Docker socket"]
  end

  prom["Prometheus<br/>metrics and alert rules"]
  alloy["Grafana Alloy<br/>log shipper"]
  loki["Loki<br/>log storage, 48 hours"]
  graf["Grafana<br/>dashboards"]
  am["Alertmanager<br/>routing and grouping"]
  hook["Webhook receiver<br/>prints alerts as JSON"]

  appm --> prom
  exps --> prom
  probe --> prom
  logs --> alloy
  alloy --> loki
  prom --> graf
  loki --> graf
  prom -->|"firing alerts"| am
  am --> hook
  hook -.->|"alerts are logged too"| alloy
```

Step by step:

1. **Prometheus** scrapes metrics every 15 seconds from the API, the worker, four exporters (PostgreSQL, Redis, Nginx, host) and the synthetic probe, and keeps 3 days of data.
2. **Grafana Alloy** reads every container's logs through the Docker socket and ships them to **Loki**, which keeps 48 hours.
3. **Grafana** shows both in two provisioned dashboards (all dashboards are code, not clicked together).
4. Prometheus evaluates 16 alert rules. When one fires, it sends the alert to **Alertmanager**, which groups and routes it.
5. In this project the receiver is a tiny webhook service that prints each alert as a JSON line. In a real setup this would be Slack or PagerDuty. Because it prints to the console, fired alerts also end up in Loki and appear in Grafana.

### How a deployment works

```mermaid
flowchart TD
  start["./scripts/deploy.sh VERSION"] --> prev["Remember the version that is running"]
  prev --> build["Build and start the new version"]
  build --> reload["Reload Nginx"]
  reload --> smoke{"Smoke test passes?<br/>/ready works and an order can be created"}
  smoke -->|"yes"| done(["Deployment succeeded"])
  smoke -->|"no, after about 65 seconds"| rb["Roll back: redeploy the previous version"]
  rb --> smoke2{"Smoke test passes again?"}
  smoke2 -->|"yes"| failed(["Service restored, deployment reported as failed"])
  smoke2 -->|"no"| manual(["Manual action needed"])
```

The script never trusts a deployment because the container started. It only calls a version good when the API reports ready **and** a real order can be created. A failed deployment ends with a non-zero exit code, so a pipeline would mark it as failed even though service was restored.

### How the CI pipeline works

```mermaid
flowchart TD
  push["git push or pull request"] --> lt
  push --> sec

  subgraph lt["lint-and-test"]
    ruff["Ruff lint"] --> pytest["pytest"]
  end

  subgraph sec["security"]
    gl["Gitleaks: secret scan"]
    hl["Hadolint: Dockerfile lint"]
  end

  lt --> build
  sec --> build

  subgraph build["build-scan-push, for api and worker"]
    b["Build the image"] --> trivy["Trivy scan: fail on CRITICAL"]
    trivy --> pushimg["Push to GitHub Container Registry, main branch only"]
  end
```

## Tech stack

| Area | Tool | Why it was chosen |
|---|---|---|
| Containers | Docker, Docker Compose | Standard, and light enough for a laptop |
| Application | Python, FastAPI | Small, fast, easy to instrument |
| Database | PostgreSQL 16 with PgBouncer | A common production pairing, and it enables the connection-exhaustion drill |
| Cache and queue | Redis 7 | Widely used for both jobs |
| Reverse proxy | Nginx | Rate limiting, JSON logs, hides internal endpoints |
| Metrics and alerts | Prometheus, Alertmanager, exporters | The de facto standard |
| Logs | Loki, Grafana Alloy | Label-based logs; Alloy replaces the deprecated Promtail |
| Dashboards | Grafana, provisioned from files | Dashboards live in git |
| Synthetic probe | Blackbox exporter | Checks the service from the outside |
| CI/CD | GitHub Actions, GitHub Container Registry | Built into the repository |
| Security scanning | Trivy, Gitleaks, Hadolint | Problems found before they ship |
| Infrastructure as code | Terraform (Docker provider), Ansible | Declarative infrastructure and idempotent configuration, both run from Docker images so nothing is installed on the host |
| Automation | Make, Bash | One command per task |

## Quick start

**Requirements:** Linux with Docker Engine and Docker Compose v2, `make`, `git`, `curl` and Python 3. Terraform and Ansible run inside Docker, so they are not needed on the host. It was developed and tested on Ubuntu with Docker Engine 29.

The memory limits of all containers add up to about 1.9 GB. That is the configured ceiling, not measured usage.

```bash
git clone https://github.com/sonujha78/prodwatch.git
cd prodwatch

make up       # creates deploy/.env, starts the stack, provisions the probe with Terraform
make smoke    # about a minute later: end-to-end check of the whole stack
make urls     # prints the local addresses
```

The first start downloads images and builds the API and worker, which takes a few minutes depending on your connection.

![Smoke test and drift check output](docs/images/smoke-test.png)

| Address | What |
|---|---|
| http://localhost:8080 | The API, through Nginx |
| http://localhost:3000 | Grafana (user `admin`, password is `GRAFANA_PASSWORD` in `deploy/.env`) |
| http://localhost:9090 | Prometheus |
| http://localhost:9094 | Alertmanager |

Only Nginx listens on all network interfaces. Grafana, Prometheus, Alertmanager and Loki are bound to `127.0.0.1`. The default passwords in `deploy/.env.example` are `change-me`: change them before exposing anything.

Try the API:

```bash
curl -s -X POST localhost:8080/orders -H 'Content-Type: application/json' -d '{"item":"book","quantity":1}'
curl -s localhost:8080/orders
```

| Endpoint | Purpose |
|---|---|
| `GET /health` | Liveness: the process is up |
| `GET /ready` | Readiness: PostgreSQL and Redis are reachable |
| `POST /orders` | Create an order and queue it for processing |
| `GET /orders/{id}` | Read one order (cached for 30 seconds) |
| `GET /orders` | List recent orders |
| `GET /metrics` | Prometheus metrics (blocked at Nginx, reachable only inside the network) |

### Everyday commands

Run `make` to see them all.

| Command | What it does |
|---|---|
| `make up` / `make down` | Start the stack and provision the probe / stop it (data is kept) |
| `make smoke` | End-to-end check of the running stack |
| `make test` / `make lint` | Unit tests / lint |
| `make deploy VERSION=v5` | Deploy a version with smoke test and automatic rollback |
| `make backup` / `make restore FILE=...` | Verified backup / restore test into a scratch database |
| `make drift` | Does the real infrastructure match the Terraform code? |
| `make ansible` | Prepare the environment (add `ARGS="--check --diff"` to preview) |
| `make incident-01` ... `make incident-07` | Run an incident drill |
| `make resolve-01` ... | Resolve a drill (drill 06 recovers by itself) |
| `make destroy` | Delete everything this project created (asks first) |

## Repository layout

```text
prodwatch/
├── app/
│   ├── api/                 FastAPI service (multi-stage Dockerfile, non-root user)
│   └── worker/              Background worker
├── deploy/
│   ├── docker-compose.yml                 Application stack
│   ├── docker-compose.observability.yml   Metrics, logs, alerts, dashboards
│   ├── nginx/                             Proxy configuration
│   └── .env.example                       Settings (copied to .env by `make setup`)
├── observability/
│   ├── prometheus/          Scrape configuration and alert rules
│   ├── alertmanager/        Routing and the webhook receiver
│   ├── grafana/             Provisioned data sources and dashboards
│   ├── loki/                Log storage configuration
│   └── otel/                Grafana Alloy log-shipping configuration
├── infra/
│   ├── terraform/           Synthetic probe container, managed as code
│   └── ansible/             Idempotent environment preparation
├── incidents/               Seven reproducible drills (script, README, recorded output)
├── runbooks/                One runbook per alert, plus recovery procedures
├── scripts/                 deploy, backup, restore, requeue, drift check, smoke test
├── tests/                   Unit tests
├── docs/images/             Screenshots used in this README
├── .github/workflows/       CI pipeline
└── Makefile                 One command per task
```

## Alerts and runbooks

There are 16 alert rules, and every alert carries a link to its runbook (`runbooks/`).

| Alert | Severity | Fires when |
|---|---|---|
| `TargetDown` | critical | Prometheus cannot reach a target for 2 minutes |
| `PostgresDown` | critical | PostgreSQL is down for 1 minute |
| `RedisDown` | critical | Redis is down for 1 minute |
| `NginxDown` | critical | Nginx is down for 1 minute |
| `ApiHighErrorRate` | critical | More than 5% of requests fail for 5 minutes |
| `EdgeProbeFailed` | critical | The outside probe cannot fetch the health endpoint for 1 minute |
| `ApiHighLatency` | warning | p95 latency above 500 ms for 5 minutes |
| `CacheHitRatioLow` | warning | Cache hit ratio below 20% for 10 minutes |
| `WorkerJobsFailing` | warning | Worker jobs failing for 5 minutes |
| `WorkerReconnecting` | warning | The worker keeps reconnecting to a dependency |
| `PostgresConnectionsHigh` | warning | More than 80% of database connections in use for 5 minutes |
| `HostDiskUsageHigh` | warning | A filesystem is more than 85% full for 10 minutes |
| `HostCpuHigh` | warning | CPU above 85% for 10 minutes |
| `HostMemoryHigh` | warning | Memory above 90% for 10 minutes |
| `ApiMemoryHigh` | warning | API memory above 150 MB for 1 minute |
| `OrdersNotQueued` | warning | Orders were saved but their jobs could not be queued |

An inhibit rule stops `ApiHighLatency` from paging when `ApiHighErrorRate` already explains the problem.

![Prometheus alert rules](docs/images/alert-rules.png)

Two Grafana dashboards are provisioned from files: **Service Overview** (request rate, error ratio, p95 latency, cache hit ratio, worker throughput, memory, database connections, host CPU, scrape targets) and **Logs** (log volume by service, application errors, Nginx errors and rate-limited requests, all logs).

![Logs dashboard](docs/images/logs-dashboard.png)

![Prometheus targets, including the Terraform-managed blackbox probe](docs/images/prometheus-targets.png)

## The incident drills

Each drill lives in `incidents/NN-name/` with a `trigger.sh`, usually a `resolve.sh`, a README (scenario, expected detection, diagnosis, resolution, post-incident review), and, for most, a `last-run.txt` with the real output. Faults are switched on with settings that are off by default.

> **Run them on a throwaway stack.** Drill 06 deletes all orders and restores them from a backup, and drill 04 holds database connections for seven minutes.

| # | Drill | What goes wrong | What was measured |
|---|---|---|---|
| [01](incidents/01-high-latency/) | High latency | A release adds 800 ms to every request | p95 latency rose from a few milliseconds to roughly one second. The rollback restored it. |
| [02](incidents/02-memory-leak/) | Memory leak | Every request keeps 128 KB | API memory climbed from about 64 MiB to a 266 MiB peak. `ApiMemoryHigh` fired about 5 minutes after the leak began. |
| [03](incidents/03-bad-deployment/) | Bad deployment | A release crashes at startup | The smoke test failed after 66 seconds and the script rolled back. Service was healthy 77 seconds after the bad deploy began. 40 of 58 user requests failed in that window. |
| [04](incidents/04-db-connection-exhaustion/) | Connection exhaustion | A client hoards 92 database connections | Connections went from 7 to 99-100 of 100 and `PostgresConnectionsHigh` fired. All 830 user requests still succeeded, because PgBouncer's pool was already open. |
| [05](incidents/05-redis-failure/) | Redis failure | The cache and queue disappear | All 111 orders were accepted and all reads succeeded. 111 orders were left pending. Three alerts fired. A script re-queued all 111. |
| [06](incidents/06-accidental-data-loss/) | Accidental data loss | `DELETE FROM orders` without a WHERE clause | Restored from backup in **14 seconds** (RTO), losing the **10 orders** created after the backup (RPO). 732 of 742 orders recovered. |
| [07](incidents/07-config-drift/) | Configuration drift | Someone removes a Terraform-managed container by hand | The drift check caught it. Terraform fixed it in 1 second, and a fresh healthy probe sample appeared 7 seconds after Terraform started. |

Notes on how to read the table: the figures for drill 01 come from the dashboard. For drill 01, `ApiHighLatency` was confirmed to have fired during the run, by querying Prometheus's alert history afterwards. In drill 06, the RTO covers the restore itself, not the time to notice the problem and decide what to do, and the RPO is small only because the drill takes the backup moments before the accident. With a daily backup the real RPO would be up to a day.

### Which alerts actually fired

This comes from Prometheus's own alert history, queried after the drills (times are IST, 19 December).

| Drill | Alert | Firing window |
|---|---|---|
| 01 | `ApiHighLatency` | 17:17 to 17:24 |
| 02 | `ApiMemoryHigh` | 20:21 to 20:29 |
| 04 | `PostgresConnectionsHigh` | 21:41 to 22:05 |
| 05 | `OrdersNotQueued` | 23:00 to 23:06 |
| 05 | `RedisDown`, `WorkerReconnecting` | also fired earlier in a manual alert test, and last fired at 23:01 and 23:06 |

What this shows about the monitoring:

- **No alert fired for drills 03, 06 and 07.** Drills 03 and 07 were over faster than their alerts wait (2 minutes), so only the deploy script and the drift check noticed. Drill 06 is silent by nature: nothing alerts when orders disappear. That is a real gap, listed under next steps.
- **Two alerts fired outside the drills.** `HostDiskUsageHigh` is a genuine warning that the laptop's disk went above 85%. One `TargetDown` for the cAdvisor target lasted about 3 minutes, most likely while cAdvisor was being removed from the stack, so it was a side effect of that change and not a failure.

### Drill 01: high latency

The p95 latency panel steps up the moment the "release" is deployed and stays flat until it is rolled back. A step rather than a slope, with unchanged traffic and normal CPU, points at the release instead of load.

![Latency step during incident 01](docs/images/incident-01-latency.png)

### Drill 02: memory leak

The `api` line climbs in a straight line while `worker` and `redis` stay flat. That shape means a leak rather than load. After the rollback, memory returns to about 64 MiB.

![Memory climb during incident 02](docs/images/incident-02-memory-leak.png)

The container did not get OOM-killed in this run, which was a surprise. Memory flattened near the limit once the traffic script finished, and the host has swap enabled, which lets a container with only a memory limit spill into swap. The lesson is recorded in the drill's README.

### Drills 03 and 04: deployment and database connections

The same dashboard shows both. In the bottom panel, the `api` target drops out for about a minute at 21:19 (the bad deployment and its rollback). The Postgres connections panel jumps to the `max_connections` line at 21:35 (the hoarding client).

![Scrape targets and Postgres connections during incidents 03 and 04](docs/images/incident-03-04-overview.png)

### Drill 05: Redis failure

With Redis down, the API kept answering (`201` on writes, `200` on reads), while the Logs dashboard filled with `could not enqueue job` and the worker's `redis error, retrying`. The worker did not crash and picked up again by itself once Redis returned. The 111 orders that never reached the queue were re-queued with `scripts/requeue_pending.sh`.

![Application errors during incident 05](docs/images/incident-05-logs.png)

![Service overview during incident 05](docs/images/incident-05-overview.png)

## CI/CD and security

The workflow in `.github/workflows/ci.yml` runs on every push and pull request.

- **Lint and test:** Ruff and pytest.
- **Security:** Gitleaks scans the history for secrets, Hadolint lints both Dockerfiles.
- **Build, scan, push:** the images are built, scanned with Trivy (the build fails on a fixable CRITICAL vulnerability), and, on `main`, pushed to GitHub Container Registry tagged with the commit and `latest`.

![CI runs](docs/images/ci-passing.png)

Container hardening: multi-stage builds, a non-root user, health checks, memory limits, internal-only networks for the data tier, and no secrets in git (`deploy/.env` is ignored, only the example is committed).

Deployments go through `scripts/deploy.sh`, which smoke-tests the new version and rolls back automatically. The CI pipeline builds and publishes images, but the actual deployment is the script on the local machine, not a pipeline stage.

## Infrastructure as code

- **Terraform** manages the synthetic probe container (`infra/terraform/`) with the Docker provider. It runs from the official Terraform image through `scripts/tf.sh`. `scripts/drift_check.sh` runs `terraform plan -detailed-exitcode` to answer a simple question: does reality still match the code?
- **Ansible** prepares the environment (`infra/ansible/`): it checks the machine has enough RAM and disk, creates the backup folder, creates `deploy/.env` from the example without ever overwriting it, keeps it private (`0600`), makes the scripts executable, and generates a ready-to-install cron schedule for daily backups. It is idempotent: the second run changes nothing. `--check --diff` reports drift without changing anything. It runs from a small Docker image through `scripts/ansible.sh`.
- **Docker Compose** describes the whole application and observability stack.

## Lessons learned

These are the real problems met while building it, not the planned ones.

1. **A security scanner's own CI action was compromised.** The pinned Trivy action version stopped resolving, because its old version tags were replaced after a supply chain attack on the action. The build failed (see the screenshot below), and I moved to a version the maintainers named as safe. Lesson: third-party actions should be pinned to a commit hash, not a tag, because tags can be moved.
2. **A worker that crashed when the queue was empty.** It waited up to 5 seconds for a job and died with a Redis timeout error, restarting in a loop. The fix was an explicit socket timeout longer than that wait, plus reconnect logic so a failing dependency never crashes the worker. It is what lets the worker ride out the Redis outage in drill 05.
3. **A monitoring tool broke on a newer Docker.** cAdvisor could not read containers on Docker 29's new image store. I removed it and built the memory panel from the application's own metrics and Redis's metrics.
4. **A port was already taken.** Alertmanager's default port was in use by something else on the machine. It is mapped to 9094 instead.
5. **A Docker memory limit does not cap swap.** In drill 07 Docker silently gave the container twice its memory limit as swap, and Terraform reported drift that was not real. Setting the swap limit explicitly fixed it. The same mechanism is the probable reason drill 02 produced no OOM kill, though that was not proven.
6. **A drift check that cries wolf gets ignored.** The first version of the drift drill reported drift on a clean setup. The cause was a Docker default that the code never stated.
7. **Measure the right thing.** One recovery time was first reported as "2 seconds" because the script read a metric sample from before the failure. Another figure was an estimate that assumed each request takes half a second. Both scripts were corrected. For drill 03 the raw output with the early wrong estimate is kept, and its README explains the correction.
8. **Stopping a bad client does not free its connections at once.** In drill 04 each hoarding session was running a 30 minute query, and PostgreSQL does not notice that a client has gone while a query is running. The connections lasted until those queries ended, about 30 minutes after they were opened (the alert cleared at 22:05). Always verify that a fix worked.

![The CI failure caused by the removed action version](docs/images/ci-trivy-failure.png)

## Design decisions and trade-offs

- **Docker Compose, not an orchestrator.** It fits on a laptop and keeps the focus on operations. The price is no scheduling, scaling or self-healing beyond restart policies.
- **A webhook receiver instead of Slack.** It works without an account. Alerts are printed as JSON, so they also flow into Loki and Grafana.
- **Faults are injected with switches, not real bugs.** That makes every drill repeatable and safe, and the switches are off by default.
- **Every drill records its own evidence.** The scripts write `last-run.txt`, so the results in this README can be checked.
- **Terraform and Ansible are small on purpose.** Terraform owns one resource and Ansible prepares the environment. That is enough to show drift detection and idempotency without inventing infrastructure the project does not need.
- **Short retention.** Prometheus keeps 3 days and Loki 48 hours to protect the laptop's disk.

## Known limitations and next steps

Not implemented, on purpose or for lack of time:

- No TLS and no certificate-expiry monitoring.
- No distributed tracing.
- No per-container resource metrics (see lesson 3).
- One worker: a backlog drains at the speed of a single worker.
- Terraform state is local. A team would use a remote backend.
- Deployment is a script on the local machine, not a pipeline stage with approvals.
- Alerts go to a log, not to a paging tool.
- Redis has no persistence, and one image (PgBouncer) uses the `latest` tag.
- Default passwords are `change-me`.

Ideas for next steps: write the order and its queue message atomically (the outbox pattern), run several workers, pin the CI actions to commit hashes, run the drift check on a schedule and alert on it, alert on a sudden drop in the order count (nothing alerts on silent data loss today), and fail a deployment fast when the new container is visibly crash-looping instead of waiting out the whole smoke test.

## License

Released under the [MIT License](LICENSE).

Built by [@sonujha78](https://github.com/sonujha78), step by step, with every step committed.
