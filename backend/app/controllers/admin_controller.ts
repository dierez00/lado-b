import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import type { TransactionClientContract } from '@adonisjs/lucid/types/database'
import { DateTime } from 'luxon'
import { ApiError, isDuplicate } from '../exceptions/api_error.js'
import { syncAnnouncement } from '../services/announcements.js'
import { catalogToday, genresForMovies, serializeMovie, type MovieRow } from '../services/catalog.js'
import { calendarDate, replaceSeats, serializeShowtime, showtimeQueryBuilder, utcSql, venueDateTime } from '../services/cinema.js'
import { movieInput, roomInput, screenInput } from '../validators/cinema.js'
import { pageValidator } from '../validators/engagement.js'

export async function requireAdmin({ auth, response }: HttpContext) {
  response.header('Cache-Control', 'no-store')
  if ((await auth.authenticate()).role !== 'admin') {
    throw new ApiError(403, 'FORBIDDEN', 'Only an administrator can manage the cinema.')
  }
}

function notFound() {
  return new ApiError(404, 'NOT_FOUND', 'That item was not found.')
}

function referenced(message: string) {
  return new ApiError(409, 'RESOURCE_IN_USE', message)
}

function duplicate(message: string) {
  return new ApiError(409, 'RESOURCE_EXISTS', message)
}

async function movieView(id: number) {
  const row = await db.from('movies').where('id', id).first() as MovieRow | undefined
  if (!row) throw notFound()
  const genres = await genresForMovies([id])
  return serializeMovie(row, genres.get(id) ?? [], catalogToday())
}

async function roomView(id: number) {
  const row = await db.from('rooms').where('id', id).first()
  if (!row) throw notFound()
  return serializeRoom(row)
}

function serializeRoom(row: { id: number, cinema_id: number, name: string, row_count: number, seats_per_row: number }) {
  return {
    id: row.id, cinemaId: row.cinema_id, name: row.name,
    rowCount: row.row_count, seatsPerRow: row.seats_per_row,
  }
}

async function screeningView(id: number) {
  const row = await showtimeQueryBuilder().where('s.id', id).first()
  if (!row) throw notFound()
  return serializeShowtime(row)
}

async function replaceGenres(trx: TransactionClientContract, movieId: number, ids: number[]) {
  if (ids.length && (await trx.from('genres').whereIn('id', ids).select('id')).length !== ids.length) {
    throw new ApiError(422, 'INVALID_GENRES', 'Choose genres from the catalog.')
  }
  await trx.from('movie_genres').where('movie_id', movieId).delete()
  if (ids.length) {
    await trx.table('movie_genres').multiInsert(ids.map((genreId) => ({ movie_id: movieId, genre_id: genreId })))
  }
}

export default class AdminController {
  async summary(ctx: HttpContext) {
    await requireAdmin(ctx)
    const tables = ['movies', 'events', 'showtimes', 'rooms', 'reservations'] as const
    const totals = await Promise.all(tables.map(async (table) =>
      Number((await db.from(table).count('* as total').first())?.total ?? 0)))
    return { data: Object.fromEntries(tables.map((table, index) => [table, totals[index]])) }
  }

  async movies(ctx: HttpContext) {
    await requireAdmin(ctx)
    const { page = 1, perPage = 20 } = await pageValidator.validate(ctx.request.qs())
    const result = await db.from('movies').orderBy('title').orderBy('id').paginate(page, perPage)
    const rows = result.all() as MovieRow[]
    const genres = await genresForMovies(rows.map((row) => row.id))
    const today = catalogToday()
    return {
      data: rows.map((row) => serializeMovie(row, genres.get(row.id) ?? [], today)),
      meta: { page, perPage, total: Number(result.total) },
    }
  }

  async createMovie(ctx: HttpContext) { return this.saveMovie(ctx) }
  async updateMovie(ctx: HttpContext) { return this.saveMovie(ctx, Number(ctx.params.id)) }

  private async saveMovie(ctx: HttpContext, id?: number) {
    await requireAdmin(ctx)
    const input = await movieInput.validate(ctx.request.body())
    const releaseDay = input.releaseDate ? calendarDate(input.releaseDate) : null
    if (releaseDay && input.releaseYear != null && input.releaseYear !== releaseDay.year) {
      throw new ApiError(422, 'INVALID_RELEASE_YEAR', 'The release year must match the release date.')
    }
    const movieId = await db.transaction(async (trx) => {
      const existing = id === undefined ? null : await trx.from('movies').where('id', id).forUpdate().first()
      if (id !== undefined && !existing) throw notFound()
      const releaseDate = input.releaseDate === undefined ? (existing?.release_date ?? null) : input.releaseDate
      const releaseYear = releaseDate
        ? Number(releaseDate.slice(0, 4))
        : input.releaseYear === undefined ? (existing?.release_year ?? null) : input.releaseYear
      if (existing && existing.release_date !== releaseDate &&
          await trx.from('showtimes').where('movie_id', id!).select('id').first()) {
        throw referenced('Remove the scheduled screenings before changing this release date.')
      }
      const values = {
        title: input.title,
        synopsis: input.synopsis === undefined ? (existing?.synopsis ?? null) : input.synopsis,
        classification: input.classification === undefined ? (existing?.classification ?? null) : input.classification,
        runtime_minutes: input.runtimeMinutes === undefined ? (existing?.runtime_minutes ?? null) : input.runtimeMinutes,
        release_date: releaseDate, release_year: releaseYear,
        updated_at: trx.knexClient.fn.now(),
      }
      let movieId = id
      if (movieId === undefined) [movieId] = await trx.knexQuery().table('movies').insert(values)
      else await trx.knexQuery().table('movies').where('id', movieId).update(values)
      if (movieId === undefined) throw new Error('Movie insert returned no ID')
      if (input.genreIds !== undefined) await replaceGenres(trx, movieId, input.genreIds)
      const upcoming = releaseDate !== null && releaseDate > catalogToday().toISODate()!
      await syncAnnouncement(trx, 'release', movieId, upcoming ? input.title : null)
      return movieId
    })
    return ctx.response.status(id === undefined ? 201 : 200).send({ data: await movieView(movieId) })
  }

  async deleteMovie(ctx: HttpContext) {
    await requireAdmin(ctx)
    const id = Number(ctx.params.id)
    await db.transaction(async (trx) => {
      if (!await trx.from('movies').where('id', id).forUpdate().first()) throw notFound()
      if (await trx.from('showtimes').where('movie_id', id).select('id').first()) {
        throw referenced('This movie still has scheduled screenings.')
      }
      await syncAnnouncement(trx, 'release', id, null)
      await trx.from('movies').where('id', id).delete()
    })
    return ctx.response.noContent()
  }

  async rooms(ctx: HttpContext) {
    await requireAdmin(ctx)
    const { page = 1, perPage = 20 } = await pageValidator.validate(ctx.request.qs())
    const result = await db.from('rooms').orderBy('name').orderBy('id').paginate(page, perPage)
    return { data: result.all().map(serializeRoom), meta: { page, perPage, total: Number(result.total) } }
  }

  async createRoom(ctx: HttpContext) { return this.saveRoom(ctx) }
  async updateRoom(ctx: HttpContext) { return this.saveRoom(ctx, Number(ctx.params.id)) }

  private async saveRoom(ctx: HttpContext, id?: number) {
    await requireAdmin(ctx)
    const input = await roomInput.validate(ctx.request.body())
    const roomId = await db.transaction(async (trx) => {
      const existing = id === undefined ? null : await trx.from('rooms').where('id', id).forUpdate().first()
      if (id !== undefined && !existing) throw notFound()
      if (!await trx.from('cinemas').where('id', input.cinemaId).first()) {
        throw new ApiError(422, 'INVALID_CINEMA', 'Choose an existing cinema.')
      }
      const layoutChanged = !existing || existing.row_count !== input.rowCount || existing.seats_per_row !== input.seatsPerRow
      if (existing && (layoutChanged || existing.cinema_id !== input.cinemaId) &&
          await trx.from('showtimes').where('room_id', id!).select('id').first()) {
        throw referenced('A scheduled room cannot change its cinema or seat layout.')
      }
      const values = {
        cinema_id: input.cinemaId, name: input.name,
        row_count: input.rowCount, seats_per_row: input.seatsPerRow,
      }
      let roomId = id
      try {
        if (roomId === undefined) [roomId] = await trx.table('rooms').insert(values)
        else await trx.from('rooms').where('id', roomId).update(values)
      } catch (error) {
        if (isDuplicate(error)) throw duplicate('This cinema already has a room with that name.')
        throw error
      }
      if (roomId === undefined) throw new Error('Room insert returned no ID')
      if (layoutChanged) await replaceSeats(trx, roomId, input.rowCount, input.seatsPerRow)
      return roomId
    })
    return ctx.response.status(id === undefined ? 201 : 200).send({ data: await roomView(roomId) })
  }

  async deleteRoom(ctx: HttpContext) {
    await requireAdmin(ctx)
    const id = Number(ctx.params.id)
    await db.transaction(async (trx) => {
      if (!await trx.from('rooms').where('id', id).forUpdate().first()) throw notFound()
      if (await trx.from('showtimes').where('room_id', id).select('id').first()) {
        throw referenced('This room still has scheduled screenings.')
      }
      await trx.from('rooms').where('id', id).delete()
    })
    return ctx.response.noContent()
  }

  async showtimes(ctx: HttpContext) {
    await requireAdmin(ctx)
    const { page = 1, perPage = 20 } = await pageValidator.validate(ctx.request.qs())
    const result = await showtimeQueryBuilder().orderBy('s.starts_at', 'desc').orderBy('s.id', 'desc')
      .paginate(page, perPage)
    return { data: result.all().map(serializeShowtime), meta: { page, perPage, total: Number(result.total) } }
  }

  async createShowtime(ctx: HttpContext) { return this.saveShowtime(ctx) }
  async updateShowtime(ctx: HttpContext) { return this.saveShowtime(ctx, Number(ctx.params.id)) }

  private async saveShowtime(ctx: HttpContext, id?: number) {
    await requireAdmin(ctx)
    const input = await screenInput.validate(ctx.request.body())
    const showtimeId = await db.transaction(async (trx) => {
      const existing = id === undefined ? null : await trx.from('showtimes').where('id', id).forUpdate().first()
      if (id !== undefined && !existing) throw notFound()
      const movie = await trx.from('movies').where('id', input.movieId).forUpdate().first()
      const room = await trx.from('rooms').where('id', input.roomId).forUpdate().first()
      const venue = room ? await trx.from('cinemas').where('id', room.cinema_id).first() : null
      const startsAt = venueDateTime(input.startsAt, venue?.time_zone ?? 'UTC')
      const starts = utcSql(startsAt)
      if (existing && existing.movie_id === input.movieId && existing.room_id === input.roomId &&
          existing.starts_at === starts && Boolean(existing.published) === input.published) return id!
      if (existing && await trx.from('reservations').where('showtime_id', id!).select('id').first()) {
        throw referenced('A screening with reservations cannot be changed.')
      }
      if (!movie || !room || !venue) throw new ApiError(422, 'INVALID_SCREENING', 'Choose an existing movie and room.')
      if (startsAt <= DateTime.utc() || (movie.release_date && startsAt.setZone(venue.time_zone).toISODate()! < movie.release_date)) {
        throw new ApiError(422, 'INVALID_SHOWTIME_DATE', 'Schedule a future screening on or after the movie release date.')
      }
      const values = { movie_id: input.movieId, room_id: input.roomId, starts_at: starts, published: input.published }
      try {
        if (id === undefined) return (await trx.table('showtimes').insert(values))[0]
        await trx.from('showtimes').where('id', id).update(values)
        return id
      } catch (error) {
        if (isDuplicate(error)) throw duplicate('This room already has a screening at that start time.')
        throw error
      }
    })
    return ctx.response.status(id === undefined ? 201 : 200).send({ data: await screeningView(showtimeId) })
  }

  async deleteShowtime(ctx: HttpContext) {
    await requireAdmin(ctx)
    const id = Number(ctx.params.id)
    await db.transaction(async (trx) => {
      if (!await trx.from('showtimes').where('id', id).forUpdate().first()) throw notFound()
      if (await trx.from('reservations').where('showtime_id', id).select('id').first()) {
        throw referenced('A screening with reservations cannot be deleted.')
      }
      await trx.from('showtimes').where('id', id).delete()
    })
    return ctx.response.noContent()
  }
}
