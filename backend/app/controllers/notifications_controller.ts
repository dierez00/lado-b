import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import { DateTime } from 'luxon'
import { ApiError } from '../exceptions/api_error.js'
import { pageValidator } from '../validators/engagement.js'

export default class NotificationsController {
  async index({ auth, request, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    const { page = 1, perPage = 20 } = await pageValidator.validate(request.qs())
    const result = await db.from('notifications as n')
      .leftJoin('notification_reads as nr', (join) => {
        join.on('nr.notification_id', '=', 'n.id').andOnVal('nr.user_id', '=', user.id)
      })
      .select('n.id', 'n.kind', 'n.source_id', 'n.title', 'n.created_at', 'nr.read_at')
      .orderBy('n.id', 'desc').paginate(page, perPage)
    return {
      data: result.all().map((row) => ({
        id: row.id, kind: row.kind, sourceId: row.source_id, title: row.title,
        createdAt: DateTime.fromSQL(row.created_at as string, { zone: 'utc' }).toISO(), read: row.read_at !== null,
      })),
      meta: { page, perPage, total: Number(result.total) },
    }
  }

  async markRead({ auth, params, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    const notificationId = Number(params.id)
    await db.transaction(async (trx) => {
      const notification = await trx.from('notifications').where('id', notificationId).select('id').forShare().first()
      if (!notification) throw new ApiError(404, 'NOTIFICATION_NOT_FOUND', 'That notification was not found.')
      await trx.knexQuery().table('notification_reads')
        .insert({ user_id: user.id, notification_id: notificationId })
        .onConflict(['user_id', 'notification_id']).merge(['user_id'])
    })
    return response.noContent()
  }
}
