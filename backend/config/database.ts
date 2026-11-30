import env from '#start/env'
import { defineConfig } from '@adonisjs/lucid'
import type { ConnectionOptions } from 'mysql2'

const connection = {
  host: env.get('DB_HOST'),
  port: env.get('DB_PORT'),
  user: env.get('DB_USER'),
  password: env.get('DB_PASSWORD'),
  database: env.get('DB_DATABASE'),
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
