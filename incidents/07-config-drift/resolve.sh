#!/usr/bin/env bash
# Resolve incident 07: reconcile the infrastructure with the Terraform code.
set -euo pipefail
cd "$(dirname "$0")/../.."
./scripts/tf.sh apply -auto-approve
./scripts/drift_check.sh
