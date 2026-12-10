import { randomUUID } from 'node:crypto'
import limiter from '@adonisjs/limiter/services/main'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import { catalogToday } from '../../app/services/catalog.js'
import { createTmdbClient, TmdbHttpError, type TmdbClient } from '../../app/services/catalog_sync.js'
import { MovieDirectory } from '../../app/services/movie_directory.js'
import { useDirectory } from '../helpers/directory.js'

const base = 1970000000 + Math.floor(Math.random() * 100000) * 100

function found(id: number, title: string, extra: Record<string, unknown> = {}) {
  return {
    id, title, overview: 'An old film.', release_date: '1972-03-14', poster_path: '/old.jpg',
    vote_average: 8.7, genre_ids: [18], adult: false, ...extra,
  }
}

function details(id: number, extra: Record<string, unknown> = {}) {
  return { ...found(id, `Old film ${id}`), runtime: 175, genres: [{ id: 18, name: 'Drama' }], ...extra }
}

/** A TMDB stand-in that records the searches and detail lookups it receives. */
function fakeClient(results: unknown[], detail: (id: number) => unknown = details) {
  const searches: [string, number | undefined][] = []
  const lookups: number[] = []
  const unused = async () => { throw new Error('not used by the hybrid search') }
  const client: TmdbClient = {
    label: 'fake', nowPlaying: unused, upcoming: unused, genres: unused,
    async search(query, year) {
      searches.push([query, year])
      return results
    },
    async details(id) {
      lookups.push(id)
      return detail(id)
    },
  }
  return { client, searches, lookups }
}

async function removeFilms(tmdbIds: number[]) {
  const ids = (await db.from('movies').whereIn('tmdb_id', tmdbIds).select('id')).map((row) => row.id)
  if (ids.length === 0) return
  await db.from('notifications').where('kind', 'release').whereIn('source_id', ids).delete()
  await db.from('movies').whereIn('id', ids).delete()
}

test.group('Hybrid movie search', (group) => {
  group.each.teardown(() => useDirectory(null))

  test('a search with few local matches adds TMDB suggestions and keeps the local page intact', async ({ client, assert }) => {
    const tag = randomUUID()
    const [local] = await db.table('movies').insert({ title: `Local ${tag}`, tmdb_id: base + 1 })
    // Stored under another title, as when TMDB matches a translated one.
    const [translated] = await db.table('movies').insert({ title: 'Translated title', tmdb_id: base + 2 })
    const tmdb = fakeClient([
      found(base + 1, `Local ${tag}`), found(base + 2, 'Translated title'), found(base + 3, `Remote ${tag}`),
      found(base + 4, 'Adult', { adult: true }), { id: 'broken' }, null,
    ])
    useDirectory(tmdb.client)
    try {
      const response = await client.get('/movies/search').qs({ q: tag })
      response.assertStatus(200)
      const { data, meta, suggestions } = response.body()
      assert.deepEqual(data.map((movie: { id: number }) => movie.id), [local])
      assert.deepEqual(meta, { page: 1, perPage: 20, total: 1 })
      assert.deepEqual(suggestions.map((film: { id: number | null, tmdbId: number }) => [film.id, film.tmdbId]),
        [[translated, base + 2], [null, base + 3]])
      assert.deepEqual(suggestions[1], {
        id: null, tmdbId: base + 3, title: `Remote ${tag}`, synopsis: 'An old film.', releaseYear: 1972,
        posterUrl: 'https://image.tmdb.org/t/p/w500/old.jpg', catalogRating: 8.7, source: 'tmdb',
      })
    } finally {
      await removeFilms([base + 1, base + 2])
    }
  })

  test('TMDB is asked only for a title search whose local matches are few and all on the page', async ({ client, assert }) => {
    const tag = randomUUID()
    const tmdb = fakeClient([found(base + 5, 'Remote')])
    useDirectory(tmdb.client)
    const ids: number[] = []
    const search = async (qs: Record<string, unknown>) => (await client.get('/movies/search').qs(qs)).body().suggestions
    try {
      for (let index = 0; index < 2; index++) ids.push((await db.table('movies').insert({ title: `${tag} ${index}` }))[0])
      assert.isEmpty(await search({}), 'no title')
      assert.isEmpty(await search({ q: 'x' }), 'one letter')
      assert.isEmpty(await search({ q: tag, page: 2 }), 'not the first page')
      assert.isEmpty(await search({ q: tag, perPage: 1 }), 'more local matches on the next page')
      assert.isEmpty(tmdb.searches)
      assert.lengthOf(await search({ q: tag }), 1)
      for (let index = 2; index < 5; index++) ids.push((await db.table('movies').insert({ title: `${tag} ${index}` }))[0])
      assert.isEmpty(await search({ q: tag }), 'enough local matches')
      assert.lengthOf(tmdb.searches, 1)
      assert.isUndefined((await client.get('/movies').qs({ q: tag })).body().suggestions)
    } finally {
      await db.from('movies').whereIn('id', ids).delete()
    }
  })

  test('the year and genre filters also apply to the suggestions', async ({ client, assert }) => {
    const drama = await db.from('genres').where('tmdb_id', 18).firstOrFail()
    const [localGenre] = await db.table('genres').insert({ name: `Local ${randomUUID()}` })
    const tmdb = fakeClient([found(base + 6, 'Drama'), found(base + 7, 'Comedy', { genre_ids: [35] })])
    useDirectory(tmdb.client)
    try {
      const q = randomUUID()
      const narrowed = await client.get('/movies/search').qs({ q, year: 1972, genreId: drama.id })
      assert.deepEqual(narrowed.body().suggestions.map((film: { tmdbId: number }) => film.tmdbId), [base + 6])
      assert.deepEqual(tmdb.searches, [[q, 1972]])
      const local = await client.get('/movies/search').qs({ q, genreId: localGenre })
      assert.isEmpty(local.body().suggestions)
      assert.lengthOf(tmdb.searches, 1)
    } finally {
      await db.from('genres').where('id', localGenre).delete()
    }
  })

  test('the search still answers when TMDB fails or is not configured', async ({ client, assert }) => {
    const broken = fakeClient([])
    broken.client.search = async () => { throw new Error('TMDB is down') }
    for (const tmdb of [broken.client, null]) {
      useDirectory(tmdb)
      const response = await client.get('/movies/search').qs({ q: randomUUID() })
      response.assertStatus(200)
      assert.deepEqual(response.body(), { data: [], meta: { page: 1, perPage: 20, total: 0 }, suggestions: [] })
    }
  })

  test('opening a suggestion imports it once, with its details, and then finds it locally', async ({ client, assert }) => {
    const id = base + 10
    const tmdb = fakeClient([])
    useDirectory(tmdb.client)
    try {
      const first = await client.post('/movies/import').json({ tmdbId: id })
      first.assertStatus(201)
      assert.deepInclude(first.body().data, { title: `Old film ${id}`, runtimeMinutes: 175, releaseYear: 1972, source: 'tmdb' })
      assert.deepEqual(first.body().data.genres.map((genre: { name: string }) => genre.name), ['Drama'])

      const again = await client.post('/movies/import').json({ tmdbId: id })
      again.assertStatus(200)
      assert.deepEqual(again.body(), first.body())
      assert.deepEqual(tmdb.lookups, [id])

      const detail = await client.get(`/movies/${first.body().data.id}`)
      assert.deepEqual(detail.body(), first.body())
      const search = await client.get('/movies/search').qs({ q: `Old film ${id}` })
      assert.deepEqual(search.body().data.map((movie: { id: number }) => movie.id), [first.body().data.id])
      // It joins the archive only: it is in neither of TMDB's current lists.
      assert.isNull((await db.from('movies').where('tmdb_id', id).firstOrFail()).listing)
    } finally {
      await removeFilms([id])
    }
  })

  test('importing an unreleased film does not notify the members', async ({ client, assert }) => {
    const id = base + 11
    const day = catalogToday().plus({ days: 30 }).toISODate()
    useDirectory(fakeClient([], () => details(id, {
      release_dates: { results: [{ iso_3166_1: 'MX', release_dates: [{ type: 3, release_date: `${day}T00:00:00.000Z` }] }] },
    })).client)
    try {
      const response = await client.post('/movies/import').json({ tmdbId: id })
      response.assertStatus(201)
      assert.equal(response.body().data.releaseDate, day)
      assert.isEmpty(await db.from('notifications').where({ kind: 'release', source_id: response.body().data.id }))
    } finally {
      await removeFilms([id])
    }
  })

  test('an import fails cleanly for invalid, unknown, adult and unreachable films', async ({ client, assert }) => {
    const id = base + 12
    const attempt = async (tmdb: TmdbClient | null, body: object = { tmdbId: id }) => {
      useDirectory(tmdb)
      const response = await client.post('/movies/import').json(body)
      return [response.status(), response.body().error.code]
    }
    const failing = (error: Error) => fakeClient([], () => { throw error }).client
    assert.deepEqual(await attempt(null, { tmdbId: 'abc' }), [422, 'VALIDATION_FAILED'])
    assert.deepEqual(await attempt(null, {}), [422, 'VALIDATION_FAILED'])
    assert.deepEqual(await attempt(failing(new TmdbHttpError('gone', 404))), [404, 'MOVIE_NOT_FOUND'])
    assert.deepEqual(await attempt(fakeClient([], () => details(id, { adult: true })).client), [404, 'MOVIE_NOT_FOUND'])
    assert.deepEqual(await attempt(failing(new Error('TMDB is down'))), [503, 'CATALOG_UNAVAILABLE'])
    assert.deepEqual(await attempt(null), [503, 'CATALOG_UNAVAILABLE'])
    assert.isNull(await db.from('movies').where('tmdb_id', id).first())
  })

  test('imports are throttled per address', async ({ client, assert }) => {
    await limiter.clear()
    try {
      const statuses: number[] = []
      for (let count = 0; count < 21; count++) statuses.push((await client.post('/movies/import').json({})).status())
      assert.deepEqual([statuses[0], statuses[19], statuses[20]], [422, 422, 429])
    } finally {
      await limiter.clear()
    }
  })

  test('only searches that ask TMDB count towards its limit, and past it local results still work', async ({ client, assert }) => {
    await limiter.clear()
    const tag = randomUUID()
    const tmdb = fakeClient([found(base + 30, 'Remote')])
    useDirectory(tmdb.client)
    const search = async (qs: Record<string, unknown>) => {
      const response = await client.get('/movies/search').qs(qs)
      response.assertStatus(200)
      return response.body().suggestions.length
    }
    try {
      for (let count = 0; count < 35; count++) assert.equal(await search({ page: 2 }), 0)
      const shown: number[] = []
      for (let count = 0; count < 31; count++) shown.push(await search({ q: `${tag} ${count}` }))
      assert.deepEqual([shown[0], shown[29], shown[30]], [1, 1, 0])
      assert.lengthOf(tmdb.searches, 30)
    } finally {
      await limiter.clear()
    }
  })

  test('equal searches share one cached TMDB answer, and the cache stays bounded', async ({ assert }) => {
    const tmdb = fakeClient([found(base + 20, 'Cached')])
    const cache = new Map()
    const directory = new MovieDirectory(tmdb.client, cache)
    const first = await directory.search('Padrino')
    assert.deepEqual(await directory.search('PADRINO'), first)
    assert.lengthOf(tmdb.searches, 1)
    await directory.search('padrino', 1972)
    assert.lengthOf(tmdb.searches, 2)
    for (const entry of cache.values()) entry.expires = 0
    await directory.search('padrino')
    assert.lengthOf(tmdb.searches, 3)
    for (let index = 0; index < 250; index++) await directory.search(`title ${index}`)
    assert.isAtMost(cache.size, 200)
  })

  test('the TMDB client searches by title with the region, language and year', async ({ assert }) => {
    const urls: URL[] = []
    const request: typeof fetch = async (input) => {
      urls.push(new URL(String(input)))
      return Response.json({ results: [{ id: 238 }] })
    }
    const client = createTmdbClient({ token: 'fixture-token', region: 'MX', language: 'en-US', request })
    assert.deepEqual(await client.search('El Padrino & más', 1972), [{ id: 238 }])
    await client.search('El Padrino')
    assert.equal(urls[0]!.pathname, '/3/search/movie')
    assert.deepEqual(Object.fromEntries(urls[0]!.searchParams), {
      query: 'El Padrino & más', language: 'en-US', region: 'MX', include_adult: 'false', primary_release_year: '1972',
    })
    assert.isFalse(urls[1]!.searchParams.has('primary_release_year'))
  })
})
