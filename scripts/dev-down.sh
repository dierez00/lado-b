#!/usr/bin/env bash
# Stops the local API and MySQL started by scripts/dev-up.sh.
#
#   scripts/dev-down.sh           stop both; the database volume is kept
#   scripts/dev-down.sh --reset   also delete the database volume (all local data)
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

reset=0
for arg in "$@"; do
  case "$arg" in
    --reset) reset=1 ;;
    -h|--help) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

say() { printf '==> %s\n' "$*"; }
container=lado-b-dev-mysql
volume=lado-b-dev-mysql-data
pid_file=.dev/api.pid

if [ -f "$pid_file" ]; then
  pid=$(cat "$pid_file")
  if kill -0 "$pid" 2>/dev/null; then
    say "Stopping the API (pid $pid)"
    kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    for _ in $(seq 1 10); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  fi
  rm -f "$pid_file"
fi

if docker inspect "$container" >/dev/null 2>&1; then
  say "Stopping MySQL"
  if docker compose version >/dev/null 2>&1 && [ -f backend/.env ]; then
    docker compose --env-file backend/.env down
  else
    docker rm -f "$container" >/dev/null
  fi
fi

if [ "$reset" = 1 ]; then
  say "Deleting the database volume $volume"
  docker volume rm "$volume" >/dev/null 2>&1 || true
else
  say "Database volume kept. Use --reset to delete it."
fi
