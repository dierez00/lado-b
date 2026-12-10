import db from '@adonisjs/lucid/services/db'
import sample from '../../resources/tmdb_sample.json' with { type: 'json' }
import { catalogToday } from './catalog.js'
import { syncRadioProgram } from './radio_program.js'
import { retireFictionalCatalog, type RetirementSummary } from './fictional_catalog.js'
import { withSyncLock } from './sync_lock.js'
import { importTmdbMovie, upsertGenre } from './tmdb.js'

export interface TmdbList { ids: number[], totalPages: number }

/** Everything the sync needs from TMDB. The live client and the sample client both implement it. */
export interface TmdbSource {
  label: string
  nowPlaying(page: number): Promise<TmdbList>
  upcoming(page: number): Promise<TmdbList>
  genres(): Promise<{ id: number, name: string }[]>
  details(id: number): Promise<unknown>
}

/** The live client can also look films up by title. */
export interface TmdbClient extends TmdbSource {
  search(query: string, year?: number): Promise<unknown[]>
}

export class TmdbHttpError extends Error {
  constructor(message: string, readonly status: number) {
    super(message)
  }
}

export interface SyncLogger { info(message: string): void, warning(message: string): void }

const API = 'https://api.themoviedb.org/3'

export interface ClientOptions {
  token: string
  region: string
  language: string
  request?: typeof fetch
  sleep?: (ms: number) => Promise<void>
  maxAttempts?: number
  timeoutMs?: number
}

/** Seconds from a Retry-After header, capped so a cron run cannot hang. */
function retryDelay(header: string | null, attempt: number) {
  const seconds = header === null ? Number.NaN : Number(header)
  if (Number.isFinite(seconds) && seconds >= 0) return Math.min(seconds, 20) * 1000
  return Math.min(500 * 2 ** attempt, 8000)
}

export function createTmdbClient(options: ClientOptions): TmdbClient {
  const request = options.request ?? fetch
  const sleep = options.sleep ?? ((ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms)))
  const attempts = options.maxAttempts ?? 5

  async function get(path: string, params: Record<string, string>) {
    const url = new URL(`${API}${path}`)
    for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value)
    for (let attempt = 0; ; attempt++) {
      const last = attempt >= attempts - 1
      let response: Response
      try {
        response = await request(url, {
          headers: { authorization: `Bearer ${options.token}`, accept: 'application/json' },
          signal: AbortSignal.timeout(options.timeoutMs ?? 8000),
          redirect: 'error',
        })
      } catch {
        if (last) throw new Error(`TMDB ${path} failed or timed out.`)
        await sleep(retryDelay(null, attempt))
        continue
      }
      if (response.ok) return response.json() as Promise<Record<string, unknown>>
      if (response.status === 401 || response.status === 403) {
        throw new Error('TMDB rejected the access token (HTTP ' + response.status + ').')
      }
      const retryable = response.status === 429 || response.status >= 500
      if (!retryable || last) throw new TmdbHttpError(`TMDB ${path} returned HTTP ${response.status}.`, response.status)
      await sleep(retryDelay(response.headers.get('retry-after'), attempt))
    }
  }

  const list = async (path: string, page: number): Promise<TmdbList> => {
    const body = await get(path, {
      language: options.language, region: options.region, page: String(page),
    })
    const results = Array.isArray(body.results) ? body.results : []
    const ids = results
      .map((row) => (row as { id?: unknown }).id)
      .filter((id): id is number => Number.isSafeInteger(id) && (id as number) > 0)
    return { ids, totalPages: Number.isSafeInteger(body.total_pages) ? Number(body.total_pages) : 1 }
  }

  return {
    label: 'TMDB',
    nowPlaying: (page) => list('/movie/now_playing', page),
    upcoming: (page) => list('/movie/upcoming', page),
    async genres() {
      const body = await get('/genre/movie/list', { language: options.language })
      return (Array.isArray(body.genres) ? body.genres : [])
        .filter((genre: { id?: unknown, name?: unknown }) => Number.isSafeInteger(genre.id) && typeof genre.name === 'string')
        .map((genre: { id: number, name: string }) => ({ id: genre.id, name: genre.name.trim().slice(0, 80) }))
    },
    details: (id) => get(`/movie/${id}`, { language: options.language, append_to_response: 'release_dates,videos' }),
    async search(query, year) {
      const body = await get('/search/movie', {
        query, language: options.language, region: options.region, include_adult: 'false',
        ...(year === undefined ? {} : { primary_release_year: String(year) }),
      })
      return Array.isArray(body.results) ? body.results : []
    },
  }
}

/** Bundled, hand-written, TMDB-shaped sample for development without a token. */
export function createSampleSource(): TmdbSource {
  const today = catalogToday()
  const rebased = JSON.parse(JSON.stringify(sample).replace(/@([+-]\d+)/g,
    (_, days: string) => today.plus({ days: Number(days) }).toISODate()!)) as typeof sample
  const list = (ids: number[]) => async (page: number): Promise<TmdbList> =>
    ({ ids: page === 1 ? ids : [], totalPages: 1 })
  return {
    label: 'SAMPLE data (bundled fixtures, not live TMDB)',
    nowPlaying: list(rebased.now_playing),
    upcoming: list(rebased.upcoming),
    genres: async () => rebased.genres,
    details: async (id) => {
      const film = (rebased.movies as Record<string, unknown>)[String(id)]
      if (!film) throw new Error(`Sample film ${id} does not exist.`)
      return film
    },
  }
}

export interface SyncSummary {
  source: string
  genres: number
  nowPlaying: number
  upcoming: number
  imported: number
  failed: number[]
  unlisted: number
  retired: RetirementSummary
}

async function pool<T, R>(items: T[], size: number, work: (item: T) => Promise<R>) {
  const results = new Array<PromiseSettledResult<R>>(items.length)
  let next = 0
  await Promise.all(Array.from({ length: Math.min(size, items.length) }, async () => {
    while (next < items.length) {
      const index = next++
      try {
        results[index] = { status: 'fulfilled', value: await work(items[index]!) }
      } catch (reason) {
        results[index] = { status: 'rejected', reason }
      }
    }
  }))
  return results
}

async function collect(fetchPage: (page: number) => Promise<TmdbList>, pages: number) {
  const ids: number[] = []
  for (let page = 1; page <= pages; page++) {
    const result = await fetchPage(page)
    ids.push(...result.ids)
    if (page >= result.totalPages) break
  }
  return ids
}

export interface SyncOptions {
  pages: number
  region: string
  concurrency?: number
  log: SyncLogger
}

/**
 * Imports the genres, the now-playing and the upcoming lists and the details of every
 * listed film. A failed list aborts before any change to listings; a failed film is
 * skipped and reported while the rest continue. Only one sync runs at a time; a second
 * one throws SyncInProgressError.
 */
export async function syncCatalog(source: TmdbSource, options: SyncOptions): Promise<SyncSummary> {
  return withSyncLock(() => runSync(source, options))
}

async function runSync(source: TmdbSource, options: SyncOptions): Promise<SyncSummary> {
  const { log } = options
  const genres = await source.genres()
  await db.transaction(async (trx) => {
    for (const genre of genres) await upsertGenre(trx, genre)
  })

  const nowPlaying = await collect((page) => source.nowPlaying(page), options.pages)
  const upcoming = await collect((page) => source.upcoming(page), options.pages)
  const listing = new Map<number, 'now_playing' | 'upcoming'>()
  for (const id of upcoming) listing.set(id, 'upcoming')
  for (const id of nowPlaying) listing.set(id, 'now_playing')
  const ids = [...listing.keys()]

  const details = await pool(ids, options.concurrency ?? 3, (id) => source.details(id))
  const failed: number[] = []
  let imported = 0
  for (const [index, id] of ids.entries()) {
    const fetched = details[index]!
    try {
      if (fetched.status === 'rejected') throw fetched.reason
      await importTmdbMovie(id, async () => fetched.value, { region: options.region, listing: listing.get(id)! })
      imported++
    } catch (error) {
      failed.push(id)
      log.warning(`Skipped TMDB #${id}: ${error instanceof Error ? error.message : 'unknown error'}`)
    }
  }

  // Both lists were read in full: a film in neither is no longer listed.
  let unlisted = 0
  if (ids.length > 0) {
    unlisted = Number(await db.from('movies').whereNotNull('listing').whereNotNull('tmdb_id')
      .whereNotIn('tmdb_id', ids).update({ listing: null }))
  }
  const retired = await retireFictionalCatalog()
  // The ON AIR program names no film; it is refreshed so no fictional copy survives.
  await db.transaction((trx) => syncRadioProgram(trx))
  return {
    source: source.label, genres: genres.length, nowPlaying: nowPlaying.length, upcoming: upcoming.length,
    imported, failed, unlisted, retired,
  }
}
