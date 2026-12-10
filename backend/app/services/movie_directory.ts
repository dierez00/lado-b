import env from '#start/env'
import { createTmdbClient, TmdbHttpError, type TmdbClient } from './catalog_sync.js'
import { mapTmdbSearchResult, type TmdbSearchResult } from './tmdb.js'

const CACHE_MS = 10 * 60 * 1000
const CACHE_ENTRIES = 200

export type SearchCache = Map<string, { expires: number, films: TmdbSearchResult[] }>

const sharedCache: SearchCache = new Map()

const region = () => (env.get('TMDB_REGION')?.trim() || 'MX').toUpperCase()

/** One short attempt: a person is waiting, unlike in catalog:sync. */
function clientFromEnv(): TmdbClient | null {
  const token = env.get('TMDB_TOKEN')?.trim()
  if (!token) return null
  const language = env.get('TMDB_LANGUAGE')?.trim() || 'en-US'
  return createTmdbClient({ token, region: region(), language, maxAttempts: 1, timeoutMs: 4000 })
}

/**
 * TMDB as a directory of films that are not in the catalog yet. Without TMDB_TOKEN
 * it is unavailable. Resolve it from the container so tests can swap it.
 */
export class MovieDirectory {
  constructor(
    private readonly client: TmdbClient | null = clientFromEnv(),
    private readonly cache: SearchCache = sharedCache,
  ) {}

  get available() { return this.client !== null }
  get region() { return region() }

  async search(query: string, year?: number): Promise<TmdbSearchResult[]> {
    if (!this.client) return []
    const key = JSON.stringify([query.toLowerCase(), year ?? null])
    const cached = this.cache.get(key)
    if (cached && cached.expires > Date.now()) return cached.films

    const films = (await this.client.search(query, year))
      .map(mapTmdbSearchResult).filter((film) => film !== null)
    this.cache.delete(key) // Re-inserting an expired key moves it to the newest end.
    if (this.cache.size >= CACHE_ENTRIES) this.cache.delete(this.cache.keys().next().value!)
    this.cache.set(key, { expires: Date.now() + CACHE_MS, films })
    return films
  }

  /** The film's TMDB details, or null when TMDB does not list it or marks it adult. */
  async details(tmdbId: number): Promise<unknown> {
    if (!this.client) throw new Error('TMDB is not configured.')
    try {
      const film = await this.client.details(tmdbId)
      return (film as { adult?: unknown } | null)?.adult === true ? null : film
    } catch (error) {
      if (error instanceof TmdbHttpError && error.status === 404) return null
      throw error
    }
  }
}
