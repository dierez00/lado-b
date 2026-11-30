import db from '@adonisjs/lucid/services/db'
import { DateTime } from 'luxon'
import { ApiError, isDuplicate } from '../exceptions/api_error.js'
import { seatLabel, serializeShowtime, showtimeQueryBuilder, utcSql, fromUtcSql } from './cinema.js'

function occupied() {
  return new ApiError(409, 'SEATS_UNAVAILABLE', 'One or more seats are no longer available.')
}

function isOccupiedIndex(error: unknown) {
  if (!isDuplicate(error) || typeof error !== 'object' || error === null) return false
  const message = 'sqlMessage' in error ? error.sqlMessage : 'message' in error ? error.message : null
  return typeof message === 'string' &&
    /for key ['`](?:[^'`]*\.)?reservation_seats_showtime_seat_unique['`]\s*$/i.test(message)
}

export async function reserveSeats(userId: number, showtimeId: number, ids: number[]) {
  const seatIds = [...ids].sort((a, b) => a - b)
  try {
    return await db.transaction(async (trx) => {
      // The screening is the serialization point for booking and administrative edits.
      const showtime = await trx.from('showtimes').where('id', showtimeId).forUpdate().first()
      if (!showtime || !showtime.published) {
        throw new ApiError(404, 'SHOWTIME_NOT_FOUND', 'That screening is not available.')
      }
      const now = DateTime.utc()
      if (fromUtcSql(showtime.starts_at) <= now) {
        throw new ApiError(422, 'SHOWTIME_STARTED', 'That screening has already started.')
      }
      const seats = await trx.from('seats').where('room_id', showtime.room_id)
        .whereIn('id', seatIds).orderBy('id').select('id')
      if (seats.length !== seatIds.length) {
        throw new ApiError(422, 'SEAT_OUTSIDE_ROOM', 'Choose seats from this screening room.')
      }
      const taken = await trx.from('reservation_seats').where('showtime_id', showtimeId)
        .whereIn('seat_id', seatIds).orderBy('seat_id').forUpdate().first()
      if (taken) throw occupied()

      const [reservationId] = await trx.table('reservations').insert({
        user_id: userId, showtime_id: showtimeId, created_at: utcSql(now),
      })
      await trx.table('reservation_seats').multiInsert(seatIds.map((seatId) => ({
        reservation_id: reservationId, showtime_id: showtimeId,
        seat_id: seatId, room_id: showtime.room_id,
      })))
      return reservationId
    })
  } catch (error) {
    if (isOccupiedIndex(error)) throw occupied()
    throw error
  }
}

export async function reservationsFor(userId: number, options: {
  page?: number, perPage?: number, showtimeId?: number, reservationId?: number
} = {}) {
  const { page = 1, perPage = 20, showtimeId, reservationId } = options
  const query = db.from('reservations').where('user_id', userId)
    .select('id', 'showtime_id', 'created_at').orderBy('id', 'desc')
  if (showtimeId !== undefined) query.where('showtime_id', showtimeId)
  if (reservationId !== undefined) query.where('id', reservationId)
  const result = await query.paginate(page, perPage)
  const records = result.all()
  const meta = { page, perPage, total: Number(result.total) }
  if (!records.length) return { data: [], meta }

  const screeningRows = await showtimeQueryBuilder().whereIn('s.id', records.map((row) => row.showtime_id))
  const screenings = new Map(screeningRows.map((row) => [row.id, serializeShowtime(row)]))
  const seatRows = await db.from('reservation_seats as rs').join('seats as t', 'rs.seat_id', 't.id')
    .whereIn('rs.reservation_id', records.map((row) => row.id))
    .select('rs.reservation_id', 't.id', 't.row_label', 't.seat_number')
    .orderBy('t.row_label').orderBy('t.seat_number')
  const byReservation = new Map<number, { id: number, label: string }[]>()
  for (const row of seatRows) {
    const list = byReservation.get(row.reservation_id) ?? []
    list.push({ id: row.id, label: seatLabel(row.row_label, row.seat_number) })
    byReservation.set(row.reservation_id, list)
  }
  return {
    data: records.map((row) => ({
      id: row.id, showtime: screenings.get(row.showtime_id)!,
      seats: byReservation.get(row.id) ?? [],
      createdAt: fromUtcSql(row.created_at).toISO(), simulated: true,
    })),
    meta,
  }
}
