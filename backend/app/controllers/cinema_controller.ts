import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import { DateTime } from 'luxon'
import { ApiError } from '../exceptions/api_error.js'
import { calendarDate, seatLabel, serializeShowtime, showtimeQueryBuilder, utcSql } from '../services/cinema.js'
import { reservationsFor, reserveSeats } from '../services/reservations.js'
import { reservationInput, reservationsQuery, showtimeQuery } from '../validators/cinema.js'

export default class CinemaController {
  async cinemas() {
    const rows = await db.from('cinemas').select('id', 'name', 'city', 'time_zone').orderBy('name').orderBy('id')
    const rooms = await db.from('rooms').select('id', 'cinema_id', 'name').orderBy('name').orderBy('id')
    const grouped = new Map<number, { id: number, name: string }[]>()
    for (const room of rooms) {
      const group = grouped.get(room.cinema_id) ?? []
      group.push({ id: room.id, name: room.name })
      grouped.set(room.cinema_id, group)
    }
    return { data: rows.map((row) => ({
      id: row.id, name: row.name, city: row.city, timeZone: row.time_zone,
      rooms: grouped.get(row.id) ?? [],
    })) }
  }

  async showtimes({ request }: HttpContext) {
    const { page = 1, perPage = 20, movieId, cinemaId, date } = await showtimeQuery.validate(request.qs())
    const query = showtimeQueryBuilder().where('s.published', true)
      .where('s.starts_at', '>', utcSql(DateTime.utc()))
    if (movieId !== undefined) query.where('s.movie_id', movieId)
    if (cinemaId !== undefined) query.where('c.id', cinemaId)
    if (date !== undefined) {
      calendarDate(date)
      const venueQuery = db.from('cinemas').distinct('time_zone')
      if (cinemaId !== undefined) venueQuery.where('id', cinemaId)
      const zones = await venueQuery
      if (!zones.length) return { data: [], meta: { page, perPage, total: 0 } }
      query.where((matching) => {
        for (const zone of zones) {
          const day = calendarDate(date, zone.time_zone)
          matching.orWhere((range) => {
            range.where('c.time_zone', zone.time_zone)
              .where('s.starts_at', '>=', utcSql(day))
              .where('s.starts_at', '<', utcSql(day.plus({ days: 1 })))
          })
        }
      })
    }
    const result = await query.orderBy('s.starts_at').orderBy('s.id').paginate(page, perPage)
    return { data: result.all().map(serializeShowtime), meta: { page, perPage, total: Number(result.total) } }
  }

  async seats({ params, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const showtime = await showtimeQueryBuilder().where('s.id', params.id).where('s.published', true)
      .where('s.starts_at', '>', utcSql(DateTime.utc())).first()
    if (!showtime) throw new ApiError(404, 'SHOWTIME_NOT_FOUND', 'That screening is not available.')
    const rows = await db.from('seats as t').leftJoin('reservation_seats as rs', (join) => {
      join.on('t.id', 'rs.seat_id').andOnVal('rs.showtime_id', showtime.id)
    }).where('t.room_id', showtime.room_id)
      .select('t.id', 't.row_label', 't.seat_number', 'rs.seat_id as occupied')
      .orderBy('t.row_label').orderBy('t.seat_number')
    return { data: {
      showtime: serializeShowtime(showtime),
      seats: rows.map((row) => ({
        id: row.id, row: row.row_label, number: row.seat_number,
        label: seatLabel(row.row_label, row.seat_number), available: row.occupied === null,
      })),
    } }
  }

  async reserve({ auth, request, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    const { showtimeId, seatIds } = await reservationInput.validate(request.body())
    const id = await reserveSeats(user.id, showtimeId, seatIds)
    const { data } = await reservationsFor(user.id, { reservationId: id })
    return response.created({ data: data[0] })
  }

  async reservations({ auth, request, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    return reservationsFor(user.id, await reservationsQuery.validate(request.qs()))
  }
}
