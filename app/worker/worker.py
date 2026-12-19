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

JOBS_PROCESSED = Counter("worker_jobs_processed_total", "Jobs processed", ["result"])
JOB_DURATION = Histogram("worker_job_duration_seconds", "Job processing time")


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


def process_job(conn, cache, payload):
    order_id = payload["order_id"]
    time.sleep(0.5)  # simulate real work
    with conn, conn.cursor() as cur:
        cur.execute("UPDATE orders SET status = 'processed' WHERE id = %s", (order_id,))
    cache.delete(f"order:{order_id}")
    return order_id


def main():
    start_http_server(METRICS_PORT)
    cache = redis.Redis.from_url(REDIS_URL, decode_responses=True)
    conn = psycopg2.connect(DATABASE_URL)
    logger.info("worker started")

    while True:
        item = cache.blpop(JOB_QUEUE, timeout=5)
        if item is None:
            continue
        start = time.perf_counter()
        try:
            order_id = process_job(conn, cache, json.loads(item[1]))
            JOBS_PROCESSED.labels("success").inc()
            logger.info(f"processed order {order_id}")
        except Exception as exc:
            conn.rollback()
            JOBS_PROCESSED.labels("failure").inc()
            logger.error(f"job failed: {exc}")
        finally:
            JOB_DURATION.observe(time.perf_counter() - start)


if __name__ == "__main__":
    main()
