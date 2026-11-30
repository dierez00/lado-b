import { defineConfig } from '@adonisjs/core/bodyparser'

export default defineConfig({
  allowedMethods: ['POST', 'PATCH'],
  json: { types: ['application/json'], limit: '32kb', strict: true },
})
