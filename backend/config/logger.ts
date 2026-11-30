import env from '#start/env'
import { defineConfig } from '@adonisjs/core/logger'

const config = defineConfig({
  default: 'app',
  loggers: {
    app: {
      enabled: true,
      name: 'lado-b-api',
      level: env.get('LOG_LEVEL'),
      redact: ['req.headers.authorization', 'req.headers.cookie'],
    },
  },
})

export default config

declare module '@adonisjs/core/types' {
  export interface LoggersList extends InferLoggers<typeof config> {}
}
