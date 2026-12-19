#!/usr/bin/env bash
# Run Terraform from the official Docker image, so nothing is installed on the host.
# Usage: ./scripts/tf.sh init | plan | apply -auto-approve | ...
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOCK=/var/run/docker.sock
exec docker run --rm \
  --user "$(id -u):$(id -g)" \
  --group-add "$(stat -c '%g' "$SOCK")" \
  -e HOME=/tmp -e TF_IN_AUTOMATION=1 \
  -v "$ROOT/infra/terraform:/work" -w /work \
  -v "$SOCK:$SOCK" \
  hashicorp/terraform:1.9 "$@"
