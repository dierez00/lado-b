import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import { DateTime } from 'luxon'
import { ApiError, isDuplicate } from '../exceptions/api_error.js'
import { syncAnnouncement } from '../services/announcements.js'
import { eventValidator, pageValidator, type eventTypes } from '../validators/engagement.js'

interface EventRow {
  id: number
  title: string
  description: string
  venue: string
  type: typeof eventTypes[number]
  starts_at: string
}

function serialize({ id, title, description, venue, type, starts_at }: EventRow) {
  return { id, title, description, venue, type, startsAt: DateTime.fromSQL(starts_at, { zone: 'utc' }).toISO() }
}

export default class EventsController {
  async index({ request }: HttpContext) {
    const { page = 1, perPage = 20 } = await pageValidator.validate(request.qs())
    const result = await db.from('events').orderBy('starts_at').orderBy('id').paginate(page, perPage)
    return { data: (result.all() as EventRow[]).map(serialize), meta: { page, perPage, total: Number(result.total) } }
  }

  async show({ params }: HttpContext) {
    const item = await db.from('events').where('id', params.id).first() as EventRow | undefined
    if (!item) throw new ApiError(404, 'EVENT_NOT_FOUND', 'That event was not found.')
    return { data: serialize(item) }
  }

  async create({ auth, request, response }: HttpContext) {
    const user = await auth.authenticate()
    if (user.role !== 'admin') throw new ApiError(403, 'FORBIDDEN', 'Only an administrator can publish events.')
    const input = await eventValidator.validate(request.body())
    const startsAt = DateTime.fromISO(input.startsAt, { setZone: true })
    if (!/T\d\d:\d\d(?::\d\d(?:\.\d{1,3})?)?(?:Z|[+-]\d\d:\d\d)$/.test(input.startsAt) || !startsAt.isValid || Math.abs(startsAt.offset) > 14 * 60 || startsAt.toUTC().year < 2000 || startsAt.toUTC().year > 2200) {
      throw new ApiError(422, 'INVALID_EVENT_DATE', 'Use an ISO date and time with a UTC offset.')
    }
    const { stored, created } = await db.transaction(async (trx) => {
      const identity = {
        type: input.type, title: input.title, venue: input.venue,
        starts_at: startsAt.toUTC().toFormat('yyyy-MM-dd HH:mm:ss'),
      }
      let stored: EventRow
      let created: boolean
      try {
        const [id] = await trx.table('events').insert({ ...identity, description: input.description })
        stored = await trx.from('events').where('id', id).firstOrFail() as EventRow
        created = true
      } catch (error) {
        if (!isDuplicate(error)) throw error
        stored = await trx.from('events').where(identity).firstOrFail() as EventRow
        created = false
      }
      await syncAnnouncement(trx, 'event', stored.id, stored.title)
      return { stored, created }
    })
    return response.status(created ? 201 : 200).send({ data: serialize(stored) })
  }
}
