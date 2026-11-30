import { DateTime } from 'luxon'
import { utcSql } from '../services/cinema.js'
import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import vine from '@vinejs/vine'
import { ApiError } from '../exceptions/api_error.js'
import { catalogToday, genresForMovies, serializeMovie, type MovieRow } from '../services/catalog.js'

const listValidator = vine.compile(vine.object({
  page: vine.number().positive().withoutDecimals().max(10000).optional(),
  perPage: vine.number().positive().withoutDecimals().max(50).optional(),
  sort: vine.enum(['popularity', 'release', 'rating'] as const).optional(),
  q: vine.string().trim().maxLength(100).optional(),
  year: vine.number().withoutDecimals().min(1888).max(2200).optional(),
  genreId: vine.number().withoutDecimals().positive().optional(),
}))

type Sort = 'popularity' | 'release' | 'rating'

function literalSubstring(value: string) {
  return `%${value.replaceAll('#', '##').replaceAll('%', '#%').replaceAll('_', '#_')}%`
}

export default class CatalogController {
  async nowShowing({ request }: HttpContext) {
    return this.list(request.qs(), 'nowShowing')
  }

  async upcoming({ request }: HttpContext) {
    return this.list(request.qs(), 'upcoming')
  }

  async search({ request }: HttpContext) {
    return this.list(request.qs(), 'archive')
  }

  private async list(query: unknown, shelf: 'nowShowing' | 'upcoming' | 'archive') {
    const upcoming = shelf === 'upcoming'
    const input = await listValidator.validate(query)
    const today = catalogToday()
    const movies = db.from('movies as m').select('m.*').whereNull('m.retired_at')
    if (upcoming) movies.where('m.release_date', '>', today.toISODate()!)
    if (shelf === 'nowShowing') {
      movies.where('m.release_date', '<=', today.toISODate()!)
        .whereExists(db.from('showtimes as s').whereColumn('s.movie_id', 'm.id')
          .where('s.published', true).where('s.starts_at', '>', utcSql(DateTime.utc())))
    }
    if (input.q) movies.whereRaw("m.title LIKE ? ESCAPE '#'", [literalSubstring(input.q)])
    if (input.year !== undefined) movies.where('m.release_year', input.year)
    if (input.genreId !== undefined) {
      movies.whereExists(db.from('movie_genres as mg').whereColumn('mg.movie_id', 'm.id').where('mg.genre_id', input.genreId))
    }
    const sort: Sort = input.sort ?? (upcoming ? 'release' : 'popularity')
    switch (sort) {
      case 'release':
        movies.orderByRaw('m.release_date IS NULL').orderBy('m.release_date', upcoming ? 'asc' : 'desc')
        break
      case 'rating':
        movies.orderBy('m.catalog_rating', 'desc')
        break
      case 'popularity':
        movies.orderBy('m.popularity', 'desc')
        break
    }
    movies.orderBy('m.id', 'asc')

    const page = input.page ?? 1
    const perPage = input.perPage ?? 20
    const result = await movies.paginate(page, perPage)
    const rows = result.all() as MovieRow[]
    const genres = await genresForMovies(rows.map((movie) => movie.id))
    return {
      data: rows.map((movie) => serializeMovie(movie, genres.get(movie.id) ?? [], today)),
      meta: { page, perPage, total: Number(result.total) },
    }
  }

  async show({ params }: HttpContext) {
    const movie = await db.from('movies').where('id', params.id).first() as MovieRow | undefined
    if (!movie) throw new ApiError(404, 'MOVIE_NOT_FOUND', 'That movie was not found.')
    const genres = await genresForMovies([movie.id])
    return { data: serializeMovie(movie, genres.get(movie.id) ?? [], catalogToday()) }
  }

  async genres() {
    return { data: await db.from('genres').select('id', 'name').orderBy('name') }
  }
}
