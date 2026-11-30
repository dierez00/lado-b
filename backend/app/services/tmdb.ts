import db from '@adonisjs/lucid/services/db'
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

export function mapTmdbMovie(value: unknown, requestedId: number) {
  const film = record(value)
  const title = text(film.title, 255)
  if (film.id !== requestedId || title === null) throw new Error('TMDB movie response was incomplete.')

  const results = records(record(film.release_dates).results)
  const market = results.find((group) => group.iso_3166_1 === 'MX')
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
  const posterPath = typeof film.poster_path === 'string' && /^\/[\w-]+\.(?:jpe?g|png)$/i.test(film.poster_path)
    ? film.poster_path : null

  const clips = records(record(film.videos).results)
    .filter((clip) => clip.official === true && clip.site === 'YouTube' && clip.type === 'Trailer' &&
      typeof clip.key === 'string' && /^[\w-]{11}$/.test(clip.key))
    .sort((a, b) => Number(b.iso_639_1 === 'en') - Number(a.iso_639_1 === 'en'))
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
      poster_url: posterPath === null ? null : `https://image.tmdb.org/t/p/w500${posterPath}`,
      trailer_url: clips.length > 0 ? `https://www.youtube.com/watch?v=${clips[0].key}` : null,
      catalog_rating: boundedNumber(film.vote_average, 0, 10),
      popularity: boundedNumber(film.popularity, 0, 999999999) ?? 0,
    },
    genres,
  }
}

export async function fetchTmdbDetails(id: number, token: string, request: typeof fetch = fetch) {
  const url = new URL(`https://api.themoviedb.org/3/movie/${id}`)
  url.searchParams.set('language', 'en-US')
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

export async function importTmdbMovie(id: number, fetchMovie: (id: number) => Promise<unknown>) {
  const result = mapTmdbMovie(await fetchMovie(id), id)
  return db.transaction(async (trx) => {
    // Resolve concurrent first imports without changing the existing release fields.
    await trx.knexQuery().table('movies').insert(result.movie).onConflict('tmdb_id').merge(['tmdb_id'])
    const film = await trx.from('movies').where('tmdb_id', id)
      .select('id', 'release_date', 'release_year').forUpdate().firstOrFail()
    // Scheduling locks the same movie. Do not lock showtime rows here: an
    // administrative edit may already hold one while waiting for the movie.
    const scheduled = await trx.from('showtimes').where('movie_id', film.id).select('id').first()
    const releaseDate = scheduled ? film.release_date as string | null : result.movie.release_date
    const releaseYear = scheduled ? film.release_year as number | null : result.movie.release_year
    await trx.knexQuery().table('movies').where('id', film.id).update({
      ...result.movie, release_date: releaseDate, release_year: releaseYear,
      updated_at: trx.knexClient.fn.now(),
    })

    const genreIds = new Set<number>()
    for (const genre of result.genres) {
      const exact = await trx.from('genres').where('tmdb_id', genre.id).first()
      if (exact) {
        genreIds.add(exact.id)
        continue
      }

      const byName = await trx.from('genres').where('name', genre.name).first()
      if (byName) {
        if (byName.tmdb_id === null) {
          await trx.from('genres').where('id', byName.id).update({ tmdb_id: genre.id })
        }
        genreIds.add(byName.id)
        continue
      }

      const [genreId] = await trx.table('genres').insert({ name: genre.name, tmdb_id: genre.id })
      genreIds.add(genreId)
    }
    await trx.from('movie_genres').where('movie_id', film.id).delete()
    if (genreIds.size > 0) {
      await trx.table('movie_genres').multiInsert([...genreIds].map((genreId) => ({
        movie_id: film.id, genre_id: genreId,
      })))
    }
    const today = catalogToday().toISODate()!
    const future = releaseDate !== null && releaseDate > today
    await syncAnnouncement(trx, 'release', Number(film.id), future ? result.movie.title : null)
    return Number(film.id)
  })
}
