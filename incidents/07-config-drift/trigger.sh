#!/usr/bin/env bash
# Incident 07: someone changes infrastructure by hand; the drift check catches it and Terraform fixes it.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="incidents/07-config-drift/last-run.txt"

# Prints 1 only when Prometheus has a probe sample NEWER than the given epoch time and it is healthy.
probe_fresh() {
  python3 - "$1" << 'PY'
import sys, json, urllib.parse, urllib.request
since = float(sys.argv[1])
def q(expr):
    url = "http://localhost:9090/api/v1/query?query=" + urllib.parse.quote(expr)
    return json.load(urllib.request.urlopen(url))["data"]["result"]
v = q('probe_success{job="blackbox"}')
t = q('timestamp(probe_success{job="blackbox"})')
print("1" if v and t and float(t[0]["value"][1]) > since and v[0]["value"][1] == "1" else "0")
PY
}

run() {
  local t0 i
  echo "== Incident 07: configuration drift =="
  echo
  echo "[1/4] Baseline drift check (expect no drift)"
  ./scripts/drift_check.sh || true

  echo
  echo "[2/4] Manual change outside Terraform: someone removes the probe container"
  docker rm -f prodwatch-blackbox

  echo
  echo "[3/4] Drift check after the manual change (expect drift)"
  ./scripts/drift_check.sh || true

  echo
  echo "[4/4] Reconcile with Terraform"
  t0=$(date +%s)
  ./scripts/tf.sh apply -auto-approve -no-color | grep -E "Apply complete|Creation complete" || true
  echo "Terraform finished after $(( $(date +%s) - t0 )) seconds"
  echo "Waiting for a fresh successful probe sample in Prometheus (scrape interval is 15 s)"
  for i in $(seq 1 24); do
    if [ "$(probe_fresh "$t0")" = "1" ]; then
      echo "Fresh successful probe seen $(( $(date +%s) - t0 )) seconds after Terraform started"
      break
    fi
    sleep 3
  done
  echo
  echo "Final drift check (expect no drift):"
  ./scripts/drift_check.sh || true
}

run 2>&1 | tee "$OUT"
