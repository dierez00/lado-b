import db from '@adonisjs/lucid/services/db'
import type { TransactionClientContract } from '@adonisjs/lucid/types/database'
import { DateTime } from 'luxon'

export const marketZone = 'America/Mexico_City'

export interface MovieRow {
  id: number
  title: string
  synopsis: string | null
  classification: string | null
  runtime_minutes: number | null
  release_date: string | null
  release_year: number | null
  poster_url: string | null
  trailer_url: string | null
  catalog_rating: string | null
  tmdb_id: number | null
}

export interface GenreSummary {
  id: number
  name: string
}

export function catalogToday() {
  return DateTime.now().setZone(marketZone).startOf('day')
}

export async function genresForMovies(movieIds: number[], source: typeof db | TransactionClientContract = db) {
  const genres = new Map<number, GenreSummary[]>()
  if (movieIds.length === 0) return genres

  const rows = await source.from('movie_genres as mg')
    .join('genres as g', 'mg.genre_id', 'g.id')
    .whereIn('mg.movie_id', movieIds).orderBy('g.name')
    .select('mg.movie_id', 'g.id', 'g.name')
  for (const row of rows) {
    const movieId = Number(row.movie_id)
    const list = genres.get(movieId) ?? []
    list.push({ id: Number(row.id), name: row.name })
    genres.set(movieId, list)
  }
  return genres
}

export function serializeMovie(row: MovieRow, genres: GenreSummary[], today: DateTime) {
  let daysUntilRelease: number | null = null
  if (row.release_date !== null) {
    const releaseDay = DateTime.fromISO(row.release_date, { zone: marketZone })
    daysUntilRelease = Math.max(0, Math.round(releaseDay.diff(today, 'days').days))
  }
  return {
    id: row.id,
    title: row.title,
    synopsis: row.synopsis,
    classification: row.classification,
    runtimeMinutes: row.runtime_minutes,
    releaseDate: row.release_date,
    releaseYear: row.release_year,
    posterUrl: row.poster_url,
    trailerUrl: row.trailer_url,
    catalogRating: row.catalog_rating === null ? null : Number(row.catalog_rating),
    daysUntilRelease,
    source: row.tmdb_id === null ? 'local' : 'tmdb',
    genres,
  }
}
