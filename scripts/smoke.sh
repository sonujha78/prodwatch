#!/usr/bin/env bash
# End-to-end check of the running stack. Exit code 0 means everything passed.
set -uo pipefail
fail=0
check() {
  local name="$1"; shift
  if "$@" > /dev/null 2>&1; then echo "  ok    $name"; else echo "  FAIL  $name"; fail=1; fi
}

echo "Application"
check "nginx to api: /health"              curl -sf -m 5 localhost:8080/health
check "api ready (database and redis)"     curl -sf -m 5 localhost:8080/ready
check "/metrics is hidden from outside"    test "$(curl -s -m 5 -o /dev/null -w '%{http_code}' localhost:8080/metrics)" = 404
id="$(curl -sf -m 5 -X POST localhost:8080/orders -H 'Content-Type: application/json' \
      -d '{"item":"smoke","quantity":1}' | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])" 2>/dev/null)"
check "create an order"                    test -n "$id"
check "read the order back"                curl -sf -m 5 "localhost:8080/orders/$id"

echo "Observability"
check "prometheus ready"                   curl -sf -m 5 localhost:9090/-/ready
check "alertmanager ready"                 curl -sf -m 5 localhost:9094/-/ready
check "grafana healthy"                    curl -sf -m 5 localhost:3000/api/health

# Targets need a few scrape cycles after start-up, so retry for up to a minute.
targets_down() {
  curl -s -m 5 'localhost:9090/api/v1/query?query=count(up%3D%3D0)' \
    | python3 -c "import sys,json; print(len(json.load(sys.stdin)['data']['result']))" 2>/dev/null
}
targets_up() {
  curl -s -m 5 'localhost:9090/api/v1/query?query=count(up%3D%3D1)' \
    | python3 -c "import sys,json; r=json.load(sys.stdin)['data']['result']; print(int(float(r[0]['value'][1])) if r else 0)" 2>/dev/null
}
ok=1
for i in $(seq 1 20); do
  if [ "$(targets_down)" = "0" ] && [ "$(targets_up)" -ge 7 ] 2>/dev/null; then ok=0; break; fi
  sleep 3
done
if [ $ok -eq 0 ]; then echo "  ok    all prometheus targets up ($(targets_up) targets)"; else echo "  FAIL  all prometheus targets up"; fail=1; fi

echo
if [ $fail -eq 0 ]; then echo "SMOKE TEST PASSED"; else echo "SMOKE TEST FAILED"; fi
exit $fail
