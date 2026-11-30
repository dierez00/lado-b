import { defineConfig } from '@adonisjs/core/app'

export default defineConfig({
  experimental: { shutdownInReverseOrder: true },
  commands: [
    () => import('@adonisjs/core/commands'),
    () => import('@adonisjs/lucid/commands'),
  ],
  providers: [
    () => import('@adonisjs/core/providers/app_provider'),
    () => import('@adonisjs/lucid/database_provider'),
  ],
  preloads: [() => import('#start/routes')],
  tests: {
    suites: [
      {
        name: 'functional',
        files: ['tests/functional/**/*.spec(.ts|.js)'],
        timeout: 10000,
      },
    ],
    forceExit: false,
  },
})
