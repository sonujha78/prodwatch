import os
import sys

# Point dependencies at closed ports so readiness fails fast and predictably.
os.environ["DATABASE_URL"] = "postgresql://x:x@127.0.0.1:1/x"
os.environ["REDIS_URL"] = "redis://127.0.0.1:1/0"
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "app", "api"))

from fastapi.testclient import TestClient  # noqa: E402

import main  # noqa: E402

client = TestClient(main.app)


def test_health_returns_ok():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_ready_fails_when_dependencies_down():
    response = client.get("/ready")
    assert response.status_code == 503


def test_metrics_endpoint_exposes_prometheus_data():
    client.get("/health")
    response = client.get("/metrics")
    assert response.status_code == 200
    assert "http_requests_total" in response.text


def test_order_validation_rejects_bad_quantity():
    response = client.post("/orders", json={"item": "book", "quantity": 0})
    assert response.status_code == 422


def test_order_validation_rejects_empty_item():
    response = client.post("/orders", json={"item": "", "quantity": 1})
    assert response.status_code == 422
