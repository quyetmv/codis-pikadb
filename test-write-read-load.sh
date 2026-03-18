#!/usr/bin/env bash
# 3 concurrent writers + 1 reader for Codis/Pika cluster.
# Each writer uses a different prefix and writes continuously.
# Reader fetches random keys from each prefix at intervals.

HOST=${1:-localhost}
PORT=${2:-9221}
WRITE_RATE=${3:-2000}  # ops per second per writer (default x20: 100 -> 2000)
PASSWORD=${4:-"YourStrongPass"}

if ! command -v redis-cli >/dev/null 2>&1; then
  echo "redis-cli not found; please install redis-tools."
  exit 1
fi

echo "Starting 3 writers (prefixes: user, product, order) + 1 reader (x20 HIGH LOAD)"
echo "Target: ${HOST}:${PORT}, Write rate: ${WRITE_RATE} ops/sec per writer (total: ~6000 writes/sec)"
echo "Read batch: 27 keys every 1 second"
echo "Password: $PASSWORD"
echo "Press ctrl+c to stop all processes"
echo

trap 'kill $(jobs -p) 2>/dev/null; exit' INT

# Writer 1: user prefix
write_worker_user() {
  i=0
  interval=$(awk "BEGIN {printf 1.0/${WRITE_RATE}}")
  while true; do
    key="user:${i}"
    value=$(printf "user_data_%d_%s" "$i" "$(date +%s%N)")
    redis-cli -h "$HOST" -p "$PORT" -a "$PASSWORD" SET "$key" "$value" >/dev/null 2>&1
    echo "[WRITE-USER] SET $key"
    i=$((i+1))
    sleep "$interval"
  done
}

# Writer 2: product prefix
write_worker_product() {
  i=0
  interval=$(awk "BEGIN {printf 1.0/${WRITE_RATE}}")
  while true; do
    key="product:${i}"
    value=$(printf "product_data_%d_%s" "$i" "$(date +%s%N)")
    redis-cli -h "$HOST" -p "$PORT" -a "$PASSWORD" SET "$key" "$value" >/dev/null 2>&1
    echo "[WRITE-PRODUCT] SET $key"
    i=$((i+1))
    sleep "$interval"
  done
}

# Writer 3: order prefix
write_worker_order() {
  i=0
  interval=$(awk "BEGIN {printf 1.0/${WRITE_RATE}}")
  while true; do
    key="order:${i}"
    value=$(printf "order_data_%d_%s" "$i" "$(date +%s%N)")
    redis-cli -h "$HOST" -p "$PORT" -a "$PASSWORD" SET "$key" "$value" >/dev/null 2>&1
    echo "[WRITE-ORDER] SET $key"
    i=$((i+1))
    sleep "$interval"
  done
}

# Reader: fetch multiple keys from each prefix
read_worker() {
  sleep 1  # Wait for writers to populate data
  while true; do
    echo "[READ] Fetching multiple keys (27 keys per batch)..."
    
    # Fetch multiple keys using MGET (efficient batch read) - 27 keys total
    keys=(
      "user:$((RANDOM % 500))"
      "user:$((RANDOM % 500))"
      "user:$((RANDOM % 500))"
      "user:$((RANDOM % 500))"
      "user:$((RANDOM % 500))"
      "user:$((RANDOM % 500))"
      "user:$((RANDOM % 500))"
      "user:$((RANDOM % 500))"
      "user:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "product:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
      "order:$((RANDOM % 500))"
    )
    
    # Method 1: MGET (batch read - recommended)
    echo "[READ-BATCH] MGET ${#keys[@]} keys"
    redis-cli -h "$HOST" -p "$PORT" -a "$PASSWORD" MGET "${keys[@]}" 2>/dev/null | wc -l
    
    # Method 2: Individual GET (for detailed logging) - less verbose at high load
    #echo "[READ-INDIVIDUAL] GET each key:"
    for key in "${keys[@]:0:3}"; do  # Only log first 3 keys to reduce output noise
      val=$(redis-cli -h "$HOST" -p "$PORT" -a "$PASSWORD" GET "$key" 2>/dev/null)
      if [ -n "$val" ]; then
        echo "  $key = ${val:0:20}..."  # Truncate output
      fi
    done
    
    sleep 1  # Read every 1 second (more aggressive)
  done
}

# Start all workers in background
write_worker_user &
write_worker_product &
write_worker_order &
read_worker &
read_worker &  # Extra reader for x20 load

# Wait for all background jobs
wait
