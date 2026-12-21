#!/usr/bin/env bash
# Tier B: browser fidelity check. Builds the fixture gallery for wasm (unless --no-build), serves
# it, and compares probe frames and pixels against Fixtures/Goldens in headless Chromium.
# Usage: scripts/tier-b.sh [--no-build] [--filter layout/] [--port 8766] [--browser chromium|webkit|firefox]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD=1; FILTER=""; PORT=8766; BROWSER=chromium
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-build) BUILD=0; shift;;
    --filter) FILTER="$2"; shift 2;;
    --port) PORT="$2"; shift 2;;
    --browser) BROWSER="$2"; shift 2;;
    *) echo "unknown argument $1"; exit 1;;
  esac
done
if [[ $BUILD == 1 ]]; then "$ROOT/scripts/build-wasm.sh" Examples/Gallery --debug; fi
[[ -d "$ROOT/Playwright/node_modules" ]] || (cd "$ROOT/Playwright" && npm install && npm run install-browsers)
# The Mac's two CI runners share one machine, so another job's gallery may already answer on the
# port: then take a free one, and check the server bound (a failed bind exits at once).
port_answers() { curl -s -o /dev/null --max-time 2 "http://127.0.0.1:$1/"; }
free_port() { python3 -c "import socket; s=socket.socket(); s.bind(('127.0.0.1', 0)); print(s.getsockname()[1])"; }
SERVER=""
for _ in 1 2 3 4 5; do
  if port_answers "$PORT"; then
    held=$PORT; PORT=$(free_port); echo "port $held is already answering; serving Tier B on $PORT"
  fi
  python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$ROOT/Examples/Gallery" >/dev/null 2>&1 &
  SERVER=$!
  sleep 1
  kill -0 "$SERVER" 2>/dev/null && break
  SERVER=""; PORT=$(free_port)
done
[[ -n "$SERVER" ]] || { echo "could not start the Tier B server"; exit 1; }
trap 'kill $SERVER 2>/dev/null || true' EXIT
# Wait until the server answers (a CI runner can take longer than a second to listen).
for _ in $(seq 1 60); do curl -sf "http://127.0.0.1:$PORT/index.html" >/dev/null && break; sleep 1; done
cd "$ROOT/Playwright" && node tier-b.mjs "http://127.0.0.1:$PORT/index.html" --filter "$FILTER" --browser "$BROWSER" --out "$ROOT/.build/tier-b-$BROWSER"
