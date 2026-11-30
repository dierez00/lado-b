import db from '@adonisjs/lucid/services/db'
import type { TransactionClientContract } from '@adonisjs/lucid/types/database'
import { DateTime } from 'luxon'
import { ApiError } from '../exceptions/api_error.js'

export const utcSql = (value: DateTime) => value.toUTC().toFormat('yyyy-MM-dd HH:mm:ss')
export const fromUtcSql = (value: string) => DateTime.fromSQL(value, { zone: 'utc' })

export function calendarDate(value: string, zone = 'UTC') {
  const date = DateTime.fromISO(value, { zone })
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value) || !date.isValid || date.year < 1888 || date.year > 2200) {
    throw new ApiError(422, 'INVALID_DATE', 'Enter a valid calendar date.')
  }
  return date
}

export function offsetDateTime(value: string, code = 'INVALID_SHOWTIME_DATE') {
  const instant = DateTime.fromISO(value, { setZone: true })
  if (!/T\d\d:\d\d(?::\d\d(?:\.\d{1,3})?)?(?:Z|[+-]\d\d:\d\d)$/.test(value) ||
      !instant.isValid || Math.abs(instant.offset) > 14 * 60 || instant.toUTC().year < 2000 ||
      instant.toUTC().year > 2200) {
    throw new ApiError(422, code, 'Use an ISO date and time with a UTC offset.')
  }
  return instant
}

const LOCAL_DATE_TIME = /^\d{4}-\d{2}-\d{2}T\d\d:\d\d(?::\d\d)?$/

/**
 * Resolves a showtime start. Input with a UTC offset is used as is; input without
 * one is a wall-clock time in the venue's IANA zone. Wall-clock times that do not
 * exist (spring forward) or occur twice (fall back) are rejected.
 */
export function venueDateTime(value: string, zone: string, code = 'INVALID_SHOWTIME_DATE') {
  if (!LOCAL_DATE_TIME.test(value)) return offsetDateTime(value, code)
  const wall = DateTime.fromISO(value, { zone: 'utc' })
  if (!wall.isValid || wall.year < 2000 || wall.year > 2200) {
    throw new ApiError(422, code, 'Use an ISO date and time, with or without a UTC offset.')
  }
  const wallMs = wall.toMillis()
  const day = 24 * 60 * 60 * 1000
  const offsets = new Set([wallMs - day, wallMs + day].map((ms) => DateTime.fromMillis(ms, { zone }).offset))
  const matches = [...offsets]
    .map((offset) => wallMs - offset * 60_000)
    .filter((ms, index, all) => all.indexOf(ms) === index)
    .filter((ms) => DateTime.fromMillis(ms, { zone }).toFormat("yyyy-MM-dd'T'HH:mm") === wall.toFormat("yyyy-MM-dd'T'HH:mm"))
  if (matches.length === 0) {
    throw new ApiError(422, 'NONEXISTENT_LOCAL_TIME', 'That local time does not exist in the venue time zone because clocks move forward. Choose another time.')
  }
  if (matches.length > 1) {
    throw new ApiError(422, 'AMBIGUOUS_LOCAL_TIME', 'That local time happens twice in the venue time zone because clocks move back. Choose another time.')
  }
  return DateTime.fromMillis(matches[0]!, { zone })
}

export function showtimeQueryBuilder() {
  return db.from('showtimes as s')
    .join('movies as m', 'm.id', 's.movie_id')
    .join('rooms as r', 'r.id', 's.room_id')
    .join('cinemas as c', 'c.id', 'r.cinema_id')
    .select('s.id', 's.movie_id', 's.room_id', 's.starts_at', 's.published',
      'm.title as movie_title', 'r.name as room_name', 'c.id as cinema_id',
      'c.name as cinema_name', 'c.time_zone')
}

export interface ShowtimeRow {
  id: number
  movie_id: number
  room_id: number
  starts_at: string
  published: number
  movie_title: string
  room_name: string
  cinema_id: number
  cinema_name: string
  time_zone: string
}

export function serializeShowtime(row: ShowtimeRow) {
  const instant = fromUtcSql(row.starts_at)
  const local = instant.setZone(row.time_zone)
  return {
    id: row.id, movieId: row.movie_id, movieTitle: row.movie_title,
    roomId: row.room_id, roomName: row.room_name,
    cinemaId: row.cinema_id, cinemaName: row.cinema_name, timeZone: row.time_zone,
    startsAt: instant.toISO(), localDate: local.toISODate(), localTime: local.toFormat('HH:mm'),
    published: Boolean(row.published),
  }
}

export function seatLabel(row: string, number: number) {
  return `${row}${number}`
}

export async function replaceSeats(trx: TransactionClientContract, roomId: number, rows: number, seatsPerRow: number) {
  await trx.from('seats').where('room_id', roomId).delete()
  const seats = Array.from({ length: rows * seatsPerRow }, (_, i) => ({
    room_id: roomId,
    row_label: String.fromCharCode(65 + Math.floor(i / seatsPerRow)),
    seat_number: i % seatsPerRow + 1,
  }))
  await trx.table('seats').multiInsert(seats)
}
