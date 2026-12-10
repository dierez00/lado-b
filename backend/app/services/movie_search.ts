import db from '@adonisjs/lucid/services/db'
import { ApiError } from '../exceptions/api_error.js'
import type { MovieDirectory } from './movie_directory.js'
import { importTmdbMovie, type TmdbSearchResult } from './tmdb.js'

/** With fewer local matches than this, a title search also asks TMDB. */
export const FEW_RESULTS = 5
const MAX_SUGGESTIONS = 10
const MIN_QUERY = 2

interface SearchFilters { q?: string, genreId?: number }
interface LocalResult { data: { id: number }[], meta: { page: number, total: number } }

/**
 * TMDB films that complete a short local search. Each one has a `tmdbId`, plus the
 * local `id` when it is already in the catalog (TMDB also matches translated
 * titles that the local search misses) or null when it must be imported first.
 * `lookup` is called only when TMDB is needed.
 */
export async function suggestMovies(
  lookup: (title: string) => Promise<TmdbSearchResult[]>, filters: SearchFilters, local: LocalResult,
) {
  const { q = '', genreId } = filters
  const { page, total } = local.meta
  // Every local match must be on this page, or a suggestion could repeat one.
  const complete = page === 1 && local.data.length === total
  if (q.length < MIN_QUERY || !complete || total >= FEW_RESULTS) return []

  let genreTmdbId: number | null = null
  if (genreId !== undefined) {
    const genre = await db.from('genres').where('id', genreId).select('tmdb_id').first()
    if (!genre?.tmdb_id) return []
    genreTmdbId = Number(genre.tmdb_id)
  }

  const found = (await lookup(q))
    .filter((film) => genreTmdbId === null || film.genreTmdbIds.includes(genreTmdbId))
  if (found.length === 0) return []

  const stored = await db.from('movies').whereIn('tmdb_id', found.map((film) => film.tmdbId)).select('id', 'tmdb_id')
  const localIds = new Map(stored.map((row) => [Number(row.tmdb_id), Number(row.id)]))
  const listed = new Set(local.data.map((movie) => movie.id))
  return found
    .map(({ genreTmdbIds, ...film }) => ({ id: localIds.get(film.tmdbId) ?? null, ...film, source: 'tmdb' }))
    .filter((film) => film.id === null || !listed.has(film.id))
    .slice(0, MAX_SUGGESTIONS)
}

/** Finds the film in the catalog, or imports it from TMDB. Idempotent. */
export async function importOnDemand(directory: MovieDirectory, tmdbId: number) {
  const stored = await db.from('movies').where('tmdb_id', tmdbId).select('id').first()
  if (stored) return { movieId: Number(stored.id), created: false }

  let details: unknown
  try {
    details = await directory.details(tmdbId)
  } catch {
    throw new ApiError(503, 'CATALOG_UNAVAILABLE', 'The film directory is not available. Try again later.')
  }
  if (details === null) throw new ApiError(404, 'MOVIE_NOT_FOUND', 'That movie was not found.')
  // One person opening an unreleased film must not notify every member.
  const movieId = await importTmdbMovie(tmdbId, async () => details, { region: directory.region, announce: false })
  return { movieId, created: true }
}
