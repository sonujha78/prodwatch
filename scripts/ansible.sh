#!/usr/bin/env bash
# Run Ansible from a small Docker image, so nothing is installed on the host.
# Usage: ./scripts/ansible.sh [ansible-playbook options]     e.g. --check --diff
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMG=prodwatch-ansible
if ! docker image inspect "$IMG" > /dev/null 2>&1; then
  echo "Building the Ansible image (first run only)"
  docker build -q -t "$IMG" "$ROOT/infra/ansible" > /dev/null
fi
exec docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e HOME=/tmp -e USER=ansible -e LOGNAME=ansible \
  -e HOST_PROJECT_DIR="$ROOT" \
  -v "$ROOT:/work" -w /work/infra/ansible \
  "$IMG" ansible-playbook site.yml "$@"
