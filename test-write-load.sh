#!/usr/bin/env bash
# Simple continuous write load generator for a Pika/Redis endpoint.
# Usage:
#   ./test-write-load.sh [host] [port] [rate]
# Example:
#   ./test-write-load.sh localhost 9221 100

HOST=${1:-localhost}
PORT=${2:-9221}
RATE=${3:-100}  # ops per second

if ! command -v redis-cli >/dev/null 2>&1; then
  echo "redis-cli not found; please install redis-tools or run from a container that includes it."
  exit 1
fi

echo "Writing to ${HOST}:${PORT} at ~${RATE} ops/sec (ctrl+c to stop)"

i=0
interval=$(awk "BEGIN {printf 1.0/${RATE}}")

while true; do
  key="load:",$i
  value=$(printf "%s" "$RANDOM")
  redis-cli -h "$HOST" -p "$PORT" SET "$key" "$value" >/dev/null
  i=$((i+1))
  sleep "$interval"
done
