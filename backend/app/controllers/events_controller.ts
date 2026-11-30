import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import { DateTime } from 'luxon'
import { offsetDateTime, utcSql } from '../services/cinema.js'
import { requireAdmin } from './admin_controller.js'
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

  async create(ctx: HttpContext) {
    await requireAdmin(ctx)
    const { request, response } = ctx
    const input = await eventValidator.validate(request.body())
    const startsAt = offsetDateTime(input.startsAt, 'INVALID_EVENT_DATE')
    const { stored, created } = await db.transaction(async (trx) => {
      const identity = {
        type: input.type, title: input.title, venue: input.venue,
        starts_at: utcSql(startsAt),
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

  async adminIndex(ctx: HttpContext) {
    await requireAdmin(ctx)
    return this.index(ctx)
  }

  async update(ctx: HttpContext) {
    await requireAdmin(ctx)
    const id = Number(ctx.params.id)
    const input = await eventValidator.validate(ctx.request.body())
    const values = {
      title: input.title, description: input.description, type: input.type,
      venue: input.venue, starts_at: utcSql(offsetDateTime(input.startsAt, 'INVALID_EVENT_DATE')),
    }
    const stored = await db.transaction(async (trx) => {
      if (!await trx.from('events').where('id', id).forUpdate().first()) {
        throw new ApiError(404, 'EVENT_NOT_FOUND', 'That event was not found.')
      }
      try {
        await trx.from('events').where('id', id).update(values)
      } catch (error) {
        if (isDuplicate(error)) throw new ApiError(409, 'EVENT_EXISTS', 'An event already uses those publication details.')
        throw error
      }
      await syncAnnouncement(trx, 'event', id, input.title)
      return { id, ...values }
    })
    return { data: serialize(stored) }
  }

  async destroy(ctx: HttpContext) {
    await requireAdmin(ctx)
    const id = Number(ctx.params.id)
    await db.transaction(async (trx) => {
      if (!await trx.from('events').where('id', id).forUpdate().first()) {
        throw new ApiError(404, 'EVENT_NOT_FOUND', 'That event was not found.')
      }
      await syncAnnouncement(trx, 'event', id, null)
      await trx.from('events').where('id', id).delete()
    })
    return ctx.response.noContent()
  }
}
