#!/usr/bin/env bash
# Deploy a new API version with a smoke test and automatic rollback.
#
# Usage:  ./scripts/deploy.sh <version>
# Set BAD_RELEASE=1 to build a deliberately broken release (used by incident 03).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: $0 <version>}"
C="docker compose -f deploy/docker-compose.yml -f deploy/docker-compose.observability.yml"
BASE_URL="${BASE_URL:-http://localhost:8080}"
ATTEMPTS="${ATTEMPTS:-15}"   # smoke test tries, 3 seconds apart

log() { echo "[$(date +%H:%M:%S)] $*"; }

# Nginx resolves the api address at load time, so reload it after the api container changes.
reload_nginx() { $C exec -T nginx nginx -s reload > /dev/null 2>&1 || true; }

smoke_test() {
  local i code
  for i in $(seq 1 "$ATTEMPTS"); do
    if curl -sf -m 3 "$BASE_URL/ready" > /dev/null 2>&1; then
      code=$(curl -s -m 5 -o /dev/null -w '%{http_code}' -X POST "$BASE_URL/orders" \
        -H 'Content-Type: application/json' -d '{"item":"smoke-test","quantity":1}' || true)
      if [ "$code" = "201" ]; then return 0; fi
    fi
    sleep 3
  done
  return 1
}

# Remember what is running now, so we can roll back to it.
PREV_IMAGE=""
CID="$($C ps -q api 2>/dev/null || true)"
if [ -n "$CID" ]; then
  PREV_IMAGE="$(docker inspect --format '{{.Config.Image}}' "$CID" 2>/dev/null || true)"
fi
case "$PREV_IMAGE" in
  sha256:*|"") PREV_VERSION="" ;;
  *:*)         PREV_VERSION="${PREV_IMAGE##*:}" ;;
  *)           PREV_VERSION="latest" ;;
esac

log "Deploying api version '$VERSION' (currently running: ${PREV_IMAGE:-nothing})"
API_VERSION="$VERSION" $C build --quiet api > /dev/null
API_VERSION="$VERSION" $C up -d --force-recreate api || log "docker compose up reported an error"
reload_nginx

log "Running smoke test (up to $((ATTEMPTS * 3)) seconds)"
if smoke_test; then
  log "SUCCESS: version '$VERSION' passed the smoke test"
  exit 0
fi

log "FAILED: version '$VERSION' did not pass the smoke test"
if [ -z "$PREV_VERSION" ]; then
  log "No previous version to roll back to. Manual action needed."
  exit 1
fi

log "ROLLING BACK to '$PREV_VERSION'"
unset BAD_RELEASE
API_VERSION="$PREV_VERSION" $C up -d --force-recreate api || log "docker compose up reported an error"
reload_nginx
if smoke_test; then
  log "ROLLBACK COMPLETE: version '$PREV_VERSION' is healthy again"
  exit 1   # non-zero so a pipeline marks the deployment as failed
fi
log "ROLLBACK FAILED: manual intervention required"
exit 2
