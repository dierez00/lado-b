import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'

export default class HealthController {
  async show({ response, logger }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    try {
      // Check the initial migrated table even before any users exist.
      await db.from('users').select('id').timeout(2000).first()
    } catch {
      logger.warn('Database readiness check failed')
      return response.status(503).send({
        error: { code: 'DATABASE_UNAVAILABLE', message: 'The service is not ready.' },
      })
    }

    return { data: { status: 'ready' } }
  }
}
