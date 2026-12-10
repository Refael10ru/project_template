#!/usr/bin/env bash
# Local single-node DeviceHub for development/testing (Linux, Docker).
#   bash scripts/server.sh up        start (uses the host adb server on :5037, restarted with -a)
#   bash scripts/server.sh fake N    add N fake devices (list-only: they can never be locked)
#   bash scripts/server.sh status    containers + API liveness
#   bash scripts/server.sh down      stop and delete containers + data; adb back to localhost-only
set -euo pipefail
cd "$(dirname "$0")"
DC=(docker compose -f compose.yaml)
URL=http://127.0.0.1:7100

wait_api() {
  for _ in $(seq 1 80); do curl -sf -o /dev/null "$URL/auth/contact" && return 0; sleep 3; done
  echo "DeviceHub did not come up; see: docker compose -f $(pwd)/compose.yaml logs devicehub" >&2; return 1
}

case "${1:-}" in
  up)
    if command -v adb >/dev/null; then
      adb kill-server >/dev/null 2>&1 || true
      adb -a start-server   # WARNING: listens on all interfaces (LAN can reach it) until `down`
    else
      echo "adb not installed: DeviceHub will start but see no USB devices (apt install adb / dnf install android-tools)" >&2
    fi
    "${DC[@]}" up -d
    wait_api && echo "DeviceHub up: $URL (mock auth: any name/email)";;
  fake)
    "${DC[@]}" run --rm --no-deps devicehub stf generate-fake-device fake-device-type --number "${2:-3}" 2>&1 | grep -ao 'Created fake device "[^"]*"' || true;;
  status)
    "${DC[@]}" ps
    curl -sf -o /dev/null "$URL/auth/contact" && echo "API: up" || echo "API: down";;
  down)
    "${DC[@]}" down -v
    if command -v adb >/dev/null; then adb kill-server >/dev/null 2>&1 || true; adb start-server; fi;;
  *) sed -n '2,7p' "$0"; exit 1;;
esac
