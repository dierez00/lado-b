import db from '@adonisjs/lucid/services/db'
import type { TransactionClientContract } from '@adonisjs/lucid/types/database'
import { DateTime } from 'luxon'
import { syncAnnouncement } from './announcements.js'
import { catalogToday } from './catalog.js'

type JsonRecord = Record<string, unknown>

function record(value: unknown): JsonRecord {
  return value !== null && typeof value === 'object' && !Array.isArray(value) ? value as JsonRecord : {}
}

function records(value: unknown) {
  return Array.isArray(value) ? value.map(record) : []
}

function text(value: unknown, limit: number) {
  const result = typeof value === 'string' ? value.trim().slice(0, limit) : ''
  return result === '' ? null : result
}

function regionalDate(value: unknown) {
  const day = typeof value === 'string' ? value.match(/^\d{4}-\d{2}-\d{2}(?=T|$)/)?.[0] : undefined
  return day && DateTime.fromISO(day).isValid ? day : null
}

function boundedNumber(value: unknown, min: number, max: number) {
  return typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max ? value : null
}

function posterUrl(value: unknown) {
  return typeof value === 'string' && /^\/[\w-]+\.(?:jpe?g|png)$/i.test(value)
    ? `https://image.tmdb.org/t/p/w500${value}` : null
}

/** Official YouTube Trailer first, then an official Teaser; English and newest break ties. */
export function pickTrailer(videos: unknown) {
  const rank = (clip: JsonRecord) => clip.type === 'Trailer' ? 0 : 1
  const clips = records(videos)
    .filter((clip) => clip.official === true && clip.site === 'YouTube' &&
      (clip.type === 'Trailer' || clip.type === 'Teaser') &&
      typeof clip.key === 'string' && /^[\w-]{11}$/.test(clip.key))
    .sort((a, b) => rank(a) - rank(b) ||
      Number(b.iso_639_1 === 'en') - Number(a.iso_639_1 === 'en') ||
      String(b.published_at ?? '').localeCompare(String(a.published_at ?? '')))
  return clips.length > 0 ? String(clips[0].key) : null
}

export function mapTmdbMovie(value: unknown, requestedId: number, region = 'MX') {
  const film = record(value)
  const title = text(film.title, 255)
  if (film.id !== requestedId || title === null) throw new Error('TMDB movie response was incomplete.')

  const results = records(record(film.release_dates).results)
  const market = results.find((group) => group.iso_3166_1 === region)
  const release = records(market?.release_dates)
    .filter((candidate) => candidate.type === 3 || candidate.type === 2)
    .map((candidate) => ({
      day: regionalDate(candidate.release_date),
      certification: text(candidate.certification, 20),
      type: Number(candidate.type),
    }))
    .filter((candidate) => candidate.day !== null)
    .sort((a, b) => b.type - a.type || a.day!.localeCompare(b.day!))

  const releaseDate = release[0]?.day ?? null
  // Never borrow a certification from another country.
  const classification = release.find((candidate) => candidate.certification !== null)?.certification ?? null
  const yearDate = releaseDate ?? regionalDate(film.release_date)

  const trailer = pickTrailer(record(film.videos).results)
  const genres = records(film.genres)
    .filter((genre) => Number.isSafeInteger(genre.id) && Number(genre.id) > 0 && text(genre.name, 80))
    .map((genre) => ({ id: Number(genre.id), name: text(genre.name, 80)! }))

  const runtime = boundedNumber(film.runtime, 1, 65535)
  return {
    movie: {
      tmdb_id: requestedId,
      title,
      synopsis: text(film.overview, 16000),
      classification,
      runtime_minutes: runtime === null ? null : Math.trunc(runtime),
      release_date: releaseDate,
      release_year: yearDate === null ? null : Number(yearDate.slice(0, 4)),
      poster_url: posterUrl(film.poster_path),
      trailer_url: trailer === null ? null : `https://www.youtube.com/watch?v=${trailer}`,
      catalog_rating: boundedNumber(film.vote_average, 0, 10),
      popularity: boundedNumber(film.popularity, 0, 999999999) ?? 0,
    },
    genres,
  }
}

/** One row of TMDB's /search/movie, or null when it is unusable or marked adult. */
export function mapTmdbSearchResult(value: unknown) {
  const film = record(value)
  const id = Number.isSafeInteger(film.id) ? Number(film.id) : 0
  const title = text(film.title, 255)
  if (id <= 0 || id > 4294967295 || title === null || film.adult === true) return null
  const day = regionalDate(film.release_date)
  return {
    tmdbId: id,
    title,
    synopsis: text(film.overview, 16000),
    releaseYear: day === null ? null : Number(day.slice(0, 4)),
    posterUrl: posterUrl(film.poster_path),
    catalogRating: boundedNumber(film.vote_average, 0, 10),
    genreTmdbIds: Array.isArray(film.genre_ids) ? film.genre_ids.map(Number) : [],
  }
}

export type TmdbSearchResult = NonNullable<ReturnType<typeof mapTmdbSearchResult>>

export async function fetchTmdbDetails(
  id: number, token: string, request: typeof fetch = fetch, language = 'en-US',
) {
  const url = new URL(`https://api.themoviedb.org/3/movie/${id}`)
  url.searchParams.set('language', language)
  url.searchParams.set('append_to_response', 'release_dates,videos')
  let response: Response
  try {
    response = await request(url, {
      headers: { authorization: `Bearer ${token}`, accept: 'application/json' },
      signal: AbortSignal.timeout(5000),
      redirect: 'error',
    })
  } catch {
    throw new Error('TMDB request failed or timed out.')
  }
  if (!response.ok) throw new Error(`TMDB returned HTTP ${response.status}.`)
  return response.json()
}

type Executor = Pick<TransactionClientContract, 'from' | 'table'>

/**
 * Maps one TMDB genre onto the local table: by TMDB id, else by name (which adopts
 * an older local row such as "Science fiction" so user preferences keep working),
 * else as a new row.
 */
export async function upsertGenre(trx: Executor, genre: { id: number, name: string }) {
  const exact = await trx.from('genres').where('tmdb_id', genre.id).first()
  if (exact) return Number(exact.id)
  const byName = await trx.from('genres').where('name', genre.name).first()
  if (byName) {
    if (byName.tmdb_id === null) {
      await trx.from('genres').where('id', byName.id).update({ name: genre.name, tmdb_id: genre.id })
    }
    return Number(byName.id)
  }
  const [genreId] = await trx.table('genres').insert({ name: genre.name, tmdb_id: genre.id })
  return Number(genreId)
}

export interface ImportOptions {
  region?: string
  /** undefined keeps the stored value; null clears it. */
  listing?: 'now_playing' | 'upcoming' | null
  /** false leaves the members' release announcements alone. */
  announce?: boolean
}

export async function importTmdbMovie(
  id: number, fetchMovie: (id: number) => Promise<unknown>, options: ImportOptions = {},
) {
  const result = mapTmdbMovie(await fetchMovie(id), id, options.region)
  return db.transaction(async (trx) => {
    // Resolve concurrent first imports without changing the existing release fields.
    await trx.knexQuery().table('movies').insert(result.movie).onConflict('tmdb_id').merge(['tmdb_id'])
    const film = await trx.from('movies').where('tmdb_id', id)
      .select('id', 'release_date', 'release_year').forUpdate().firstOrFail()
    // Scheduling locks the same movie. Do not lock showtime rows here: an
    // administrative edit may already hold one while waiting for the movie.
    // Simulated showtimes (seed_key "sim:...") never pin a release date: the
    // generator only schedules films that are already released.
    const scheduled = await trx.from('showtimes').where('movie_id', film.id)
      .where((query) => query.whereNull('seed_key').orWhere('seed_key', 'not like', 'sim:%'))
      .select('id').first()
    const releaseDate = scheduled ? film.release_date as string | null : result.movie.release_date
    const releaseYear = scheduled ? film.release_year as number | null : result.movie.release_year
    await trx.knexQuery().table('movies').where('id', film.id).update({
      ...result.movie, release_date: releaseDate, release_year: releaseYear,
      ...(options.listing === undefined ? {} : { listing: options.listing }),
      synced_at: trx.knexClient.raw('UTC_TIMESTAMP()'),
      updated_at: trx.knexClient.fn.now(),
    })

    const genreIds = new Set<number>()
    for (const genre of result.genres) genreIds.add(await upsertGenre(trx, genre))
    await trx.from('movie_genres').where('movie_id', film.id).delete()
    if (genreIds.size > 0) {
      await trx.table('movie_genres').multiInsert([...genreIds].map((genreId) => ({
        movie_id: film.id, genre_id: genreId,
      })))
    }
    if (options.announce !== false) {
      const today = catalogToday().toISODate()!
      const future = releaseDate !== null && releaseDate > today
      await syncAnnouncement(trx, 'release', Number(film.id), future ? result.movie.title : null)
    }
    return Number(film.id)
  })
}
