import env from '#start/env'
import { defineConfig } from '@adonisjs/lucid'
import type { ConnectionOptions } from 'mysql2'

/**
 * Resolves connection settings from DB_*. Only in production, missing values fall
 * back to Railway's MYSQL* names; development and test never read MYSQL*, so a
 * stray production credential in a local env file cannot redirect a local run.
 */
export function resolveDatabaseSettings(inProduction: boolean, source: {
  DB_HOST?: string; DB_PORT?: number; DB_USER?: string; DB_PASSWORD?: string; DB_DATABASE?: string
  MYSQLHOST?: string; MYSQLPORT?: number; MYSQLUSER?: string; MYSQLPASSWORD?: string; MYSQLDATABASE?: string
}) {
  const settings = {
    host: source.DB_HOST ?? (inProduction ? source.MYSQLHOST : undefined),
    port: source.DB_PORT ?? (inProduction ? source.MYSQLPORT : undefined),
    user: source.DB_USER ?? (inProduction ? source.MYSQLUSER : undefined),
    password: source.DB_PASSWORD ?? (inProduction ? source.MYSQLPASSWORD : undefined),
    database: source.DB_DATABASE ?? (inProduction ? source.MYSQLDATABASE : undefined),
  }
  const names = { host: 'DB_HOST', port: 'DB_PORT', user: 'DB_USER', password: 'DB_PASSWORD', database: 'DB_DATABASE' }
  const missing = Object.entries(settings)
    .filter(([, value]) => value === undefined)
    .map(([key]) => names[key as keyof typeof names])
  if (missing.length > 0) {
    throw new Error(`Missing database settings: ${missing.join(', ')} (MYSQL* names are accepted only in production).`)
  }
  return settings as { host: string; port: number; user: string; password: string; database: string }
}

const connection = {
  ...resolveDatabaseSettings(env.get('NODE_ENV') === 'production', {
    DB_HOST: env.get('DB_HOST'), DB_PORT: env.get('DB_PORT'), DB_USER: env.get('DB_USER'),
    DB_PASSWORD: env.get('DB_PASSWORD'), DB_DATABASE: env.get('DB_DATABASE'),
    MYSQLHOST: env.get('MYSQLHOST'), MYSQLPORT: env.get('MYSQLPORT'), MYSQLUSER: env.get('MYSQLUSER'),
    MYSQLPASSWORD: env.get('MYSQLPASSWORD'), MYSQLDATABASE: env.get('MYSQLDATABASE'),
  }),
  dateStrings: ['DATE', 'DATETIME'],
  connectTimeout: 2000,
} satisfies ConnectionOptions

export default defineConfig({
  connection: 'mysql',
  connections: {
    mysql: {
      client: 'mysql2',
      connection,
      pool: { min: 0, max: 10, acquireTimeoutMillis: 2000 },
      migrations: { naturalSort: true, paths: ['database/migrations'] },
    },
  },
})
