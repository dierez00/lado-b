import { Env } from '@adonisjs/core/env'

export default await Env.create(new URL('../', import.meta.url), {
  NODE_ENV: Env.schema.enum(['development', 'production', 'test'] as const),
  HOST: Env.schema.string({ format: 'host' }),
  PORT: Env.schema.number(),
  APP_KEY: Env.schema.string(),
  LOG_LEVEL: Env.schema.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent'] as const),
  // The DB_* names are the contract. When they are absent, config/database.ts
  // falls back to the MYSQL* names that Railway's MySQL service exposes.
  DB_HOST: Env.schema.string.optional({ format: 'host' }),
  DB_PORT: Env.schema.number.optional(),
  DB_USER: Env.schema.string.optional(),
  DB_PASSWORD: Env.schema.string.optional(),
  DB_DATABASE: Env.schema.string.optional(),
  MYSQLHOST: Env.schema.string.optional({ format: 'host' }),
  MYSQLPORT: Env.schema.number.optional(),
  MYSQLUSER: Env.schema.string.optional(),
  MYSQLPASSWORD: Env.schema.string.optional(),
  MYSQLDATABASE: Env.schema.string.optional(),
  // Number of reverse-proxy hops to trust for the client IP (X-Forwarded-For).
  TRUST_PROXY_HOPS: Env.schema.number.optional(),
  DEMO_PASSWORD: Env.schema.string.optional(),
  TMDB_TOKEN: Env.schema.string.optional(),
  // ISO 3166-1 region (default MX) and language (default en-US) for `catalog:sync`.
  TMDB_REGION: Env.schema.string.optional(),
  TMDB_LANGUAGE: Env.schema.string.optional(),
})
