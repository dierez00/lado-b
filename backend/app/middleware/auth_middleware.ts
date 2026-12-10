import type { HttpContext } from '@adonisjs/core/http'
import type { NextFn } from '@adonisjs/core/types/http'

/** Requires a valid bearer token. Private responses must never be cached. */
export default class AuthMiddleware {
  async handle({ auth, response }: HttpContext, next: NextFn) {
    response.header('Cache-Control', 'no-store')
    await auth.authenticate()
    return next()
  }
}
