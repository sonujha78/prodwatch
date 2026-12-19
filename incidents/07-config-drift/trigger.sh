#!/usr/bin/env bash
# Incident 07: someone changes infrastructure by hand; the drift check catches it and Terraform fixes it.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="incidents/07-config-drift/last-run.txt"

probe_value() {
  curl -s 'localhost:9090/api/v1/query?query=probe_success%7Bjob%3D%22blackbox%22%7D' \
    | python3 -c "import sys,json; r=json.load(sys.stdin)['data']['result']; print(r[0]['value'][1] if r else 'none')"
}

run() {
  local t0 i v
  echo "== Incident 07: configuration drift =="
  echo
  echo "[1/4] Baseline drift check"
  ./scripts/drift_check.sh || true
  echo "Probe result in Prometheus (1 = healthy): $(probe_value)"

  echo
  echo "[2/4] Manual change outside Terraform: someone removes the probe container"
  docker rm -f prodwatch-blackbox

  echo
  echo "[3/4] Drift check after the manual change"
  ./scripts/drift_check.sh || true

  echo
  echo "[4/4] Reconcile with Terraform"
  t0=$SECONDS
  ./scripts/tf.sh apply -auto-approve -no-color | grep -E "Apply complete|created|destroyed|changed" || true
  echo "Terraform finished after $((SECONDS - t0)) seconds"
  for i in $(seq 1 24); do
    v="$(probe_value)"
    if [ "$v" = "1" ]; then break; fi
    sleep 5
  done
  echo "Probe healthy again in Prometheus after $((SECONDS - t0)) seconds (value: $v)"
  echo
  echo "Final drift check:"
  ./scripts/drift_check.sh || true
}

run 2>&1 | tee "$OUT"
