"""Tiny alert receiver: prints each alert as a JSON log line.

In production this would be Slack, PagerDuty or email. Printing JSON to stdout
means fired alerts also flow into Loki and show up in Grafana.
"""
import json
import time
from http.server import BaseHTTPRequestHandler, HTTPServer


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        payload = json.loads(self.rfile.read(length) or b"{}")
        for alert in payload.get("alerts", []):
            print(
                json.dumps(
                    {
                        "ts": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
                        "level": "ALERT",
                        "service": "alert-webhook",
                        "status": alert.get("status"),
                        "alertname": alert["labels"].get("alertname"),
                        "severity": alert["labels"].get("severity"),
                        "summary": alert["annotations"].get("summary"),
                        "runbook": alert["annotations"].get("runbook_url"),
                    }
                ),
                flush=True,
            )
        self.send_response(200)
        self.end_headers()

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 5001), Handler).serve_forever()
