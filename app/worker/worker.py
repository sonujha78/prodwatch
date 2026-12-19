import json
import logging
import os
import time

import psycopg2
import redis
from prometheus_client import Counter, Histogram, start_http_server

DATABASE_URL = os.getenv(
    "DATABASE_URL", "postgresql://prodwatch:prodwatch@localhost:5432/prodwatch"
)
REDIS_URL = os.getenv("REDIS_URL", "redis://localhost:6379/0")
METRICS_PORT = int(os.getenv("METRICS_PORT", "9100"))
JOB_QUEUE = "jobs"

# The socket timeout must be longer than the BLPOP wait, otherwise the client
# gives up before Redis answers on an empty queue.
BLPOP_TIMEOUT = 5
REDIS_SOCKET_TIMEOUT = 15
RECONNECT_DELAY = 2

JOBS_PROCESSED = Counter("worker_jobs_processed_total", "Jobs processed", ["result"])
JOB_DURATION = Histogram("worker_job_duration_seconds", "Job processing time")
RECONNECTS = Counter(
    "worker_reconnects_total", "Reconnect attempts after a dependency error", ["target"]
)


class JsonFormatter(logging.Formatter):
    def format(self, record):
        return json.dumps(
            {
                "ts": self.formatTime(record, "%Y-%m-%dT%H:%M:%S%z"),
                "level": record.levelname,
                "service": "worker",
                "message": record.getMessage(),
            }
        )


handler = logging.StreamHandler()
handler.setFormatter(JsonFormatter())
logger = logging.getLogger("worker")
logger.setLevel(logging.INFO)
logger.addHandler(handler)
logger.propagate = False


def connect_redis():
    return redis.Redis.from_url(
        REDIS_URL,
        decode_responses=True,
        socket_timeout=REDIS_SOCKET_TIMEOUT,
        socket_connect_timeout=3,
        health_check_interval=30,
    )


def connect_db():
    return psycopg2.connect(DATABASE_URL, connect_timeout=3)


def process_job(conn, cache, payload):
    order_id = payload["order_id"]
    time.sleep(0.5)  # simulate real work
    with conn, conn.cursor() as cur:
        cur.execute("UPDATE orders SET status = 'processed' WHERE id = %s", (order_id,))
    cache.delete(f"order:{order_id}")
    return order_id


def main():
    start_http_server(METRICS_PORT)
    cache = connect_redis()
    conn = None
    logger.info("worker started")

    while True:
        # 1. Make sure dependencies are reachable; retry instead of crashing.
        try:
            if conn is None or conn.closed:
                conn = connect_db()
            item = cache.blpop(JOB_QUEUE, timeout=BLPOP_TIMEOUT)
        except redis.exceptions.RedisError as exc:
            RECONNECTS.labels("redis").inc()
            logger.error(f"redis error, retrying: {exc}")
            time.sleep(RECONNECT_DELAY)
            continue
        except psycopg2.OperationalError as exc:
            RECONNECTS.labels("postgres").inc()
            logger.error(f"database error, retrying: {exc}")
            conn = None
            time.sleep(RECONNECT_DELAY)
            continue

        if item is None:
            continue

        # 2. Process the job.
        start = time.perf_counter()
        try:
            order_id = process_job(conn, cache, json.loads(item[1]))
            JOBS_PROCESSED.labels("success").inc()
            logger.info(f"processed order {order_id}")
        except Exception as exc:
            if conn is not None and not conn.closed:
                conn.rollback()
            JOBS_PROCESSED.labels("failure").inc()
            logger.error(f"job failed: {exc}")
        finally:
            JOB_DURATION.observe(time.perf_counter() - start)


if __name__ == "__main__":
    main()
