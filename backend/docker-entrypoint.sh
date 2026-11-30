#!/bin/sh
# Production start: apply pending migrations, optionally seed, optionally sync the
# catalog, then serve.
# RUN_SEED=true also runs `node ace db:seed` (idempotent event, radio and venue
# seeds; never demo accounts). Remove the variable after the first successful deploy.
# RUN_CATALOG_SYNC=true runs `catalog:sync` then `showtimes:generate` first. A TMDB
# outage or a bad token is logged and never stops the API from starting; the sync
# is capped at 80 s so it cannot outlast the platform healthcheck. Use it for the
# first run, then rely on the scheduled cron service.
set -eu

node ace migration:run --force
if [ "${RUN_SEED:-}" = "true" ]; then
  node ace db:seed
fi
if [ "${RUN_CATALOG_SYNC:-}" = "true" ]; then
  timeout 80 node ace catalog:sync || echo "catalog:sync failed or timed out; serving the existing catalog." >&2
  timeout 30 node ace showtimes:generate --days 7 || echo "showtimes:generate failed; serving the existing programme." >&2
fi
exec node bin/server.js
