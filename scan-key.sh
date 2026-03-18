#!/usr/bin/env bash
# SCAN keys by prefix (iterate over all keys matching a pattern)
# Usage:
#   ./scan-key.sh [host] [port] [prefix] [action] [password]
# Examples:
#   ./scan-key.sh localhost 19001 "user:*" "list"          # List all user: keys
#   ./scan-key.sh localhost 19001 "product:*" "list"       # List all product: keys
#   ./scan-key.sh localhost 19001 "*" "count"              # Count all keys
#   ./scan-key.sh localhost 19001 "order:*" "del"          # Delete all order: keys
#   ./scan-key.sh localhost 19001 "user:*" "list" "YourStrongPass"

set -e

HOST=${1:-localhost}
PORT=${2:-19001}
PREFIX=${3:-"*"}
ACTION=${4:-"list"}  # list, count, del
PASSWORD=${5:-""}

if ! command -v redis-cli >/dev/null 2>&1; then
  echo "redis-cli not found; please install redis-tools."
  exit 1
fi

echo "SCAN Configuration:"
echo "  Host: $HOST"
echo "  Port: $PORT"
echo "  Pattern: $PREFIX"
echo "  Action: $ACTION"
echo

# Build redis-cli command
REDIS_CMD="redis-cli -h $HOST -p $PORT"
if [ -n "$PASSWORD" ]; then
  REDIS_CMD="$REDIS_CMD -a $PASSWORD"
fi

# Variables for iteration
CUR=0
COUNT=0
KEYS_ARRAY=()

echo "Scanning keys matching pattern: $PREFIX"
echo "=================================="

while true; do
  # SCAN: iterate over keyspace
  # redis-cli SCAN output format: cursor on line 1, then keys
  RESP=$($REDIS_CMD SCAN "$CUR" MATCH "$PREFIX" COUNT 1000 2>/dev/null)
  
  # Extract cursor (first line, trim whitespace)
  CUR=$(echo "$RESP" | head -1 | xargs)
  
  # Extract keys (lines 2+, filter empty lines)
  KEYS=$(echo "$RESP" | tail -n +2 | grep -v '^[[:space:]]*$')
  
  # Debug output (uncomment to test parsing)
  # echo "DEBUG CUR=$CUR"
  # echo "DEBUG KEYS count=$(echo "$KEYS" | wc -l)"
  # [ -n "$KEYS" ] && echo "DEBUG first key: $(echo "$KEYS" | head -1)"
  
  # Process keys based on action
  if [ -n "$KEYS" ]; then
    case "$ACTION" in
      list)
        # Just list/display keys
        echo "$KEYS"
        COUNT=$((COUNT + $(echo "$KEYS" | wc -l)))
        ;;
      get)
        # Get value of each key
        echo "$KEYS" | while read -r key; do
          if [ -n "$key" ]; then
            val=$($REDIS_CMD GET "$key" 2>/dev/null)
            echo "$key = $val"
          fi
        done
        COUNT=$((COUNT + $(echo "$KEYS" | grep -v '^[[:space:]]*$' | wc -l)))
        ;;
      count)
        # Just count keys
        COUNT=$((COUNT + $(echo "$KEYS" | grep -v '^[[:space:]]*$' | wc -l)))
        ;;
      del)
        # Delete keys (with confirmation)
        key_count=$(echo "$KEYS" | grep -v '^[[:space:]]*$' | wc -l)
        echo "Found $key_count keys to delete:"
        echo "$KEYS"
        read -p "Proceed with DELETE? (yes/no): " confirm
        if [ "$confirm" = "yes" ]; then
          # Convert space-separated keys to array for DEL command
          $REDIS_CMD DEL $(echo "$KEYS") > /dev/null 2>&1
          echo "Deleted $key_count keys"
          COUNT=$((COUNT + key_count))
        else
          echo "Cancelled"
          exit 0
        fi
        ;;
    esac
  fi
  
  # Check if cursor returned to 0 (scan complete)
  if [ "$CUR" = "0" ] || [ -z "$CUR" ]; then
    break
  fi
done

echo "=================================="
echo "Total keys processed: $COUNT"
echo "✓ Scan complete"


