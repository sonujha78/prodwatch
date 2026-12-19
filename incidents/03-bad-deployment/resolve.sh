#!/usr/bin/env bash
# Resolve incident 03: ship a fixed release. The automatic rollback already restored service;
# this deploys a healthy new version and makes it the default image tag.
set -euo pipefail
cd "$(dirname "$0")/../.."
./scripts/deploy.sh v3
docker tag prodwatch-api:v3 prodwatch-api:latest
echo "Fixed release v3 deployed and tagged as latest."
