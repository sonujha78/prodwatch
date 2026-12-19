#!/usr/bin/env bash
# Detect configuration drift: compare the real infrastructure with the Terraform code.
# Exit codes: 0 = no drift, 2 = drift detected, 1 = error.
set -uo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp)"
./scripts/tf.sh plan -detailed-exitcode -no-color -input=false > "$out" 2>&1
rc=$?
grep -E "Objects have changed|has been deleted|will be created|will be updated|will be destroyed|must be replaced|Plan:|No changes|Error|^\s+~ " "$out" | sed 's/^/  /' || true
rm -f "$out"
case $rc in
  0) echo "No drift: infrastructure matches the Terraform code"; exit 0 ;;
  2) echo "DRIFT DETECTED: infrastructure differs from the Terraform code"; exit 2 ;;
  *) echo "Terraform error (exit code $rc)"; exit 1 ;;
esac
