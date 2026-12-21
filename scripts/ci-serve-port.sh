#!/usr/bin/env bash
# Serves a directory on a fixed local port once no other server holds it, and prints the
# server's pid. 8767 stays fixed (the AsyncImage fixture names its URL), and the Mac's two
# runners (laptop-sweep and laptop-sweep-2) share one machine: when both run a browser job, the
# second server's bind fails silently and its probes reach the other job's server, which stops
# under them partway through (ERR_CONNECTION_REFUSED, "Failed to fetch"). So a job waits for the
# other's server to go, starts its own and checks that it bound.
#   server=$(scripts/ci-serve-port.sh Examples/Gallery 8767)
set -euo pipefail
dir="$1"
port="${2:-8767}"
wait_limit="${CI_SERVE_PORT_WAIT:-1200}"   # seconds
free() {
  python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.5); sys.exit(0 if s.connect_ex(('127.0.0.1', $port)) else 1)"
}
waited=0
while :; do
  if free; then
    python3 -m http.server "$port" --bind 127.0.0.1 --directory "$dir" >/dev/null 2>&1 &
    pid=$!
    sleep 1
    if kill -0 "$pid" 2>/dev/null; then
      [ "$waited" -gt 0 ] && echo "port $port was held by another server; waited ${waited}s" >&2
      echo "$pid"
      exit 0
    fi
  fi
  if [ "$waited" -ge "$wait_limit" ]; then
    echo "port $port still held after ${waited}s" >&2
    exit 1
  fi
  sleep 5
  waited=$((waited + 5))
done
