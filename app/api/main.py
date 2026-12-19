import asyncio
import json
import logging
import os
import time
import uuid

import psycopg2
import redis
from fastapi import FastAPI, HTTPException, Request, Response
from prometheus_client import (
    CONTENT_TYPE_LATEST,
    Counter,
    Histogram,
    generate_latest,
)
from psycopg2 import pool
from pydantic import BaseModel, Field

DATABASE_URL = os.getenv(
    "DATABASE_URL", "postgresql://prodwatch:prodwatch@localhost:5432/prodwatch"
)
REDIS_URL = os.getenv("REDIS_URL", "redis://localhost:6379/0")
CACHE_TTL_SECONDS = int(os.getenv("CACHE_TTL_SECONDS", "30"))
# Fault injection for incident drills. Zero means disabled.
FAULT_LATENCY_MS = int(os.getenv("FAULT_LATENCY_MS", "0"))
FAULT_MEMORY_LEAK_KB = int(os.getenv("FAULT_MEMORY_LEAK_KB", "0"))
_leaked = []  # intentionally never cleared while the fault is enabled
JOB_QUEUE = "jobs"

# Simulates a broken release that crashes at startup (used by incident 03).
if os.getenv("FAULT_CRASH_ON_START") == "1":
    raise RuntimeError("simulated bad release: invalid configuration at startup")


class JsonFormatter(logging.Formatter):
    def format(self, record):
        payload = {
            "ts": self.formatTime(record, "%Y-%m-%dT%H:%M:%S%z"),
            "level": record.levelname,
            "service": "api",
            "message": record.getMessage(),
        }
        payload.update(getattr(record, "fields", {}))
        return json.dumps(payload)


handler = logging.StreamHandler()
handler.setFormatter(JsonFormatter())
logger = logging.getLogger("api")
logger.setLevel(logging.INFO)
logger.addHandler(handler)
logger.propagate = False

REQUEST_COUNT = Counter(
    "http_requests_total", "Total HTTP requests", ["method", "path", "status"]
)
REQUEST_LATENCY = Histogram(
    "http_request_duration_seconds", "HTTP request latency", ["method", "path"]
)
CACHE_HITS = Counter("cache_hits_total", "Cache hits")
CACHE_MISSES = Counter("cache_misses_total", "Cache misses")
JOBS_ENQUEUED = Counter("jobs_enqueued_total", "Jobs pushed to the queue")
ENQUEUE_FAILURES = Counter(
    "jobs_enqueue_failures_total", "Jobs that could not be pushed to the queue"
)
CACHE_ERRORS = Counter("cache_errors_total", "Cache operations that failed")

app = FastAPI(title="prodwatch-api")

_db_pool = None
_redis = None


def get_db_pool():
    global _db_pool
    if _db_pool is None:
        _db_pool = pool.SimpleConnectionPool(
            1, int(os.getenv("DB_POOL_MAX", "10")), DATABASE_URL, connect_timeout=2
        )
        conn = _db_pool.getconn()
        try:
            with conn, conn.cursor() as cur:
                cur.execute(
                    """
                    CREATE TABLE IF NOT EXISTS orders (
                        id UUID PRIMARY KEY,
                        item TEXT NOT NULL,
                        quantity INT NOT NULL,
                        status TEXT NOT NULL DEFAULT 'pending',
                        created_at TIMESTAMPTZ NOT NULL DEFAULT now()
                    )
                    """
                )
        finally:
            _db_pool.putconn(conn)
    return _db_pool


def get_redis():
    global _redis
    if _redis is None:
        _redis = redis.Redis.from_url(
            REDIS_URL, decode_responses=True, socket_connect_timeout=2
        )
    return _redis


class OrderIn(BaseModel):
    item: str = Field(min_length=1, max_length=100)
    quantity: int = Field(gt=0, le=1000)


@app.middleware("http")
async def observe_requests(request: Request, call_next):
    start = time.perf_counter()
    status = 500
    try:
        if FAULT_LATENCY_MS and request.url.path not in ("/health", "/ready", "/metrics"):
            await asyncio.sleep(FAULT_LATENCY_MS / 1000)
        if FAULT_MEMORY_LEAK_KB and request.url.path not in ("/health", "/ready", "/metrics"):
            _leaked.append(b"x" * (FAULT_MEMORY_LEAK_KB * 1024))
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        route = request.scope.get("route")
        path = route.path if route else request.url.path
        elapsed = time.perf_counter() - start
        REQUEST_COUNT.labels(request.method, path, str(status)).inc()
        REQUEST_LATENCY.labels(request.method, path).observe(elapsed)
        logger.info(
            "request",
            extra={
                "fields": {
                    "method": request.method,
                    "path": path,
                    "status": status,
                    "duration_ms": round(elapsed * 1000, 2),
                }
            },
        )


@app.get("/health")
def health():
    """Liveness: the process is up."""
    return {"status": "ok"}


@app.get("/ready")
def ready():
    """Readiness: dependencies are reachable."""
    try:
        conn = get_db_pool().getconn()
        try:
            with conn.cursor() as cur:
                cur.execute("SELECT 1")
        finally:
            get_db_pool().putconn(conn)
        get_redis().ping()
    except Exception as exc:
        logger.error("readiness check failed", extra={"fields": {"error": str(exc)}})
        raise HTTPException(status_code=503, detail="dependencies not ready")
    return {"status": "ready"}


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)


@app.post("/orders", status_code=201)
def create_order(order: OrderIn):
    order_id = str(uuid.uuid4())
    db = get_db_pool()
    conn = db.getconn()
    try:
        with conn, conn.cursor() as cur:
            cur.execute(
                "INSERT INTO orders (id, item, quantity) VALUES (%s, %s, %s)",
                (order_id, order.item, order.quantity),
            )
    finally:
        db.putconn(conn)
    try:
        get_redis().rpush(JOB_QUEUE, json.dumps({"order_id": order_id}))
        JOBS_ENQUEUED.inc()
    except redis.exceptions.RedisError as exc:
        # The order is safely stored. It stays pending until scripts/requeue_pending.sh re-queues it.
        ENQUEUE_FAILURES.inc()
        logger.error(
            "could not enqueue job, order left pending",
            extra={"fields": {"order_id": order_id, "error": str(exc)}},
        )
    return {"id": order_id, "status": "pending"}


@app.get("/orders/{order_id}")
def get_order(order_id: str):
    cache_key = f"order:{order_id}"
    try:
        cached = get_redis().get(cache_key)
    except redis.exceptions.RedisError:
        cached = None  # cache is down: fall back to the database
        CACHE_ERRORS.inc()
    if cached:
        CACHE_HITS.inc()
        return json.loads(cached)
    CACHE_MISSES.inc()

    db = get_db_pool()
    conn = db.getconn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT id, item, quantity, status FROM orders WHERE id = %s",
                (order_id,),
            )
            row = cur.fetchone()
    except psycopg2.DataError:
        raise HTTPException(status_code=400, detail="invalid order id")
    finally:
        db.putconn(conn)

    if row is None:
        raise HTTPException(status_code=404, detail="order not found")
    result = {
        "id": str(row[0]),
        "item": row[1],
        "quantity": row[2],
        "status": row[3],
    }
    try:
        get_redis().setex(cache_key, CACHE_TTL_SECONDS, json.dumps(result))
    except redis.exceptions.RedisError:
        CACHE_ERRORS.inc()
    return result


@app.get("/orders")
def list_orders(limit: int = 20):
    limit = max(1, min(limit, 100))
    db = get_db_pool()
    conn = db.getconn()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "SELECT id, item, quantity, status FROM orders "
                "ORDER BY created_at DESC LIMIT %s",
                (limit,),
            )
            rows = cur.fetchall()
    finally:
        db.putconn(conn)
    return [
        {"id": str(r[0]), "item": r[1], "quantity": r[2], "status": r[3]}
        for r in rows
    ]
