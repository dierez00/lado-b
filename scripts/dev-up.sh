#!/usr/bin/env bash
# Starts the local LADO B backend: MySQL 8.4 in Docker, migrations, seeds, the
# catalog (TMDB when TMDB_TOKEN is set in backend/.env, else bundled SAMPLE data), the
# fictional demo accounts, and the API on 127.0.0.1. Safe to run repeatedly.
#
#   scripts/dev-up.sh              start in the background (log: .dev/api.log)
#   scripts/dev-up.sh --foreground keep the API attached to this terminal
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"
mkdir -p .dev

foreground=0
for arg in "$@"; do
  case "$arg" in
    --foreground) foreground=1 ;;
    -h|--help) sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

say() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "$1 is required but was not found on PATH. $2"; }

need docker "Install Docker Engine."
need node "Run 'nvm use' (version in .nvmrc)."
need npm "Install Node.js 22."
need curl "Install curl."
docker info >/dev/null 2>&1 || die "The Docker daemon is not reachable. Start Docker and retry."
node_major=$(node -p 'process.versions.node.split(".")[0]')
[ "$node_major" -ge 22 ] || die "Node 22 is required (found $(node -v)). Run 'nvm use'."

random_hex() { head -c "$1" /dev/urandom | od -An -tx1 | tr -d ' \n'; }

env_file=backend/.env
if [ ! -s "$env_file" ]; then
  say "Creating $env_file with generated local secrets"
  (
    umask 077
    sed -e "s/^APP_KEY=$/APP_KEY=$(random_hex 32)/" \
        -e "s/^DB_PASSWORD=$/DB_PASSWORD=$(random_hex 24)/" \
        backend/.env.example > "$env_file"
  )
fi

# Read a value from backend/.env without sourcing the file.
getenv() { grep -E "^$1=" "$env_file" | tail -n 1 | cut -d= -f2- || true; }

db_port=$(getenv DB_PORT); db_port=${db_port:-3307}
db_user=$(getenv DB_USER); db_user=${db_user:-lado_b}
db_name=$(getenv DB_DATABASE); db_name=${db_name:-lado_b}
db_password=$(getenv DB_PASSWORD)
[ -n "$db_password" ] || die "DB_PASSWORD is empty in $env_file. Set it, or delete the file to regenerate it."
host=$(getenv HOST); host=${host:-127.0.0.1}
port=$(getenv PORT); port=${port:-3333}
health_url="http://$host:$port/health"

container=lado-b-dev-mysql
volume=lado-b-dev-mysql-data

if docker compose version >/dev/null 2>&1; then
  say "Starting MySQL with Docker Compose"
  docker compose --env-file "$env_file" up -d db
elif docker inspect "$container" >/dev/null 2>&1; then
  say "Starting existing MySQL container $container"
  docker start "$container" >/dev/null
else
  # Same configuration as docker-compose.yml for hosts without the compose plugin.
  say "Starting MySQL with docker run (Docker Compose is not installed)"
  docker run -d --name "$container" --restart unless-stopped \
    -p "127.0.0.1:$db_port:3306" -v "$volume:/var/lib/mysql" \
    -e TZ=America/Monterrey -e MYSQL_RANDOM_ROOT_PASSWORD=1 \
    -e MYSQL_DATABASE="$db_name" -e MYSQL_USER="$db_user" -e MYSQL_PASSWORD="$db_password" \
    --health-cmd 'mysqladmin ping -h 127.0.0.1 -u"$MYSQL_USER" -p"$MYSQL_PASSWORD" --silent' \
    --health-interval 5s --health-timeout 5s --health-retries 30 --health-start-period 20s \
    mysql:8.4.13 >/dev/null
fi

say "Waiting for MySQL to become healthy"
for _ in $(seq 1 60); do
  status=$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$container" 2>/dev/null || echo missing)
  [ "$status" = healthy ] && break
  sleep 2
done
[ "${status:-}" = healthy ] || die "MySQL did not become healthy (status: ${status:-unknown}). If backend/.env was recreated while the old data volume remained, run scripts/dev-down.sh --reset. Logs: docker logs $container"

say "Checking the database credentials"
if ! docker exec -e MYSQL_PWD="$db_password" "$container" mysql -h 127.0.0.1 -u "$db_user" -e 'SELECT 1' "$db_name" >/dev/null 2>&1; then
  die "The database rejected the credentials in $env_file (the data volume was created with a different password). Run scripts/dev-down.sh --reset to start with a fresh database."
fi

tmdb_token=$(getenv TMDB_TOKEN)
env_file=$root/$env_file # getenv must keep working after the cd below
cd backend
export TZ=${TZ:-America/Monterrey}
# AdonisJS auto-loads backend/.env.local with higher priority than backend/.env.
# Never keep production secrets there (use a repo-root .env.railway.local, which
# Adonis does not load). As a second guard, pin the local settings in the process
# environment, which wins over every env file.
unset MYSQLHOST MYSQLPORT MYSQLUSER MYSQLPASSWORD MYSQLDATABASE MYSQL_URL
export NODE_ENV=development HOST="$host" PORT="$port" APP_KEY="$(getenv APP_KEY)" \
  DB_HOST=127.0.0.1 DB_PORT="$db_port" DB_USER="$db_user" DB_PASSWORD="$db_password" DB_DATABASE="$db_name"
if [ ! -d node_modules ]; then
  say "Installing backend dependencies"
  npm ci
fi
say "Running migrations and seeders"
node ace migration:run
node ace db:seed
if [ -n "$tmdb_token" ]; then
  say "Syncing the real catalog from TMDB (TMDB_TOKEN is set in $env_file)"
  node ace catalog:sync || say "TMDB sync failed; continuing with the catalog already in the database."
else
  say "No TMDB_TOKEN: loading the bundled SAMPLE catalog (not live TMDB data)"
  node ace catalog:sync --fixtures
fi
say "Generating the simulated showtimes and events"
node ace showtimes:generate
say "Ensuring the fictional demo accounts"
node ace dev:demo-accounts
cd "$root"

pid_file=.dev/api.pid
if [ -f "$pid_file" ] && kill -0 "$(cat "$pid_file")" 2>/dev/null; then
  say "API already running (pid $(cat "$pid_file"))"
elif curl --silent --fail --max-time 2 "$health_url" >/dev/null 2>&1; then
  die "Something else already answers on $health_url. Stop it, or change PORT in $env_file."
else
  if [ "$foreground" = 1 ]; then
    say "Starting the API on $host:$port (Ctrl+C to stop)"
    cd backend && exec node ace serve
  fi
  say "Starting the API on $host:$port (log: .dev/api.log)"
  cd backend
  setsid nohup node ace serve > "$root/.dev/api.log" 2>&1 < /dev/null &
  echo $! > "$root/$pid_file"
  cd "$root"
fi

for _ in $(seq 1 60); do
  curl --silent --fail --max-time 2 "$health_url" >/dev/null 2>&1 && ready=1 && break
  sleep 1
done
[ "${ready:-0}" = 1 ] || die "The API did not become ready. See .dev/api.log"

demo_password=$(getenv DEMO_PASSWORD); demo_password=${demo_password:-lado-b-demo-2030}
cat <<MSG

LADO B backend is ready at http://$host:$port  (GET /health -> ready)
Demo accounts (local-only fictional credentials):
  member  demo.member@example.invalid  / $demo_password
  admin   demo.admin@example.invalid   / $demo_password
Next: scripts/android-run.sh   Stop: scripts/dev-down.sh
MSG
