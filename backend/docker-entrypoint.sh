#!/bin/sh
# Production start: apply pending migrations, optionally seed, then serve.
# RUN_SEED=true also runs `node ace db:seed` (idempotent catalog, event, radio
# and screening seeds; never demo accounts). Remove the variable after the first
# successful deploy.
set -eu

node ace migration:run --force
if [ "${RUN_SEED:-}" = "true" ]; then
  node ace db:seed
fi
exec node bin/server.js
