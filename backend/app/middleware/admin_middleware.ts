import type { HttpContext } from '@adonisjs/core/http'
import type { NextFn } from '@adonisjs/core/types/http'
import { ApiError } from '../exceptions/api_error.js'

/** Requires the admin role. Runs after the auth middleware, which loads the user. */
export default class AdminMiddleware {
  async handle({ auth }: HttpContext, next: NextFn) {
    if (auth.getUserOrFail().role !== 'admin') {
      throw new ApiError(403, 'FORBIDDEN', 'Only an administrator can manage the cinema.')
    }
    return next()
  }
}
