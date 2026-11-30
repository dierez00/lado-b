import { randomUUID } from 'node:crypto'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import { catalogToday } from '../../app/services/catalog.js'
import { fetchTmdbDetails, importTmdbMovie, mapTmdbMovie } from '../../app/services/tmdb.js'

test('combines exact year and genre with literal title search; reports upcoming dates and local IDs', async ({ client, assert }) => {
  const tag = `Test-${randomUUID()}`
  const today = catalogToday()
  const year = today.year
  const future = today.plus({ days: 4 })
  const [genre] = await db.table('genres').insert({ name: tag })
  const [differentGenre] = await db.table('genres').insert({ name: `${tag}-other` })
  const fixtures = [
    { title: `${tag}% real`, release_year: year, release_date: today.toISODate() },
    { title: `${tag}x not a percent`, release_year: year, release_date: today.toISODate() },
    { title: `${tag}% different year`, release_year: year - 1 },
    { title: `${tag}% other genre`, release_year: year },
    { title: `${tag} upcoming`, release_year: future.year, release_date: future.toISODate() },
  ]
  const ids = []
  try {
    for (const [index, fixture] of fixtures.entries()) {
      const [id] = await db.table('movies').insert(fixture)
      ids.push(id)
      await db.table('movie_genres').insert({
        movie_id: id,
        genre_id: index === 3 ? differentGenre : genre,
      })
    }

    const result = await client.get('/movies/search').qs({ q: `${tag}%`, year, genreId: genre, page: 1, perPage: 1 })
    result.assertStatus(200)
    assert.deepEqual(result.body().data.map((row: { id: number }) => row.id), [ids[0]])
    assert.deepEqual(result.body().meta, { page: 1, perPage: 1, total: 1 })

    const upcoming = await client.get('/movies/upcoming').qs({ q: tag, genreId: genre })
    upcoming.assertStatus(200)
    assert.lengthOf(upcoming.body().data, 1)
    assert.deepInclude(upcoming.body().data[0], {
      id: ids[4], daysUntilRelease: 4, releaseDate: future.toISODate(), posterUrl: null, trailerUrl: null,
    })

    const movie = await client.get(`/movies/${ids[0]}`)
    movie.assertStatus(200)
    assert.deepInclude(movie.body().data, { id: ids[0], genres: [{ id: genre, name: tag }], source: 'local' })
    const notFound = await client.get('/movies/2147483647')
    notFound.assertStatus(404)
    const now = await client.get('/movies').qs({ q: tag })
    now.assertStatus(200)
    assert.deepEqual(now.body().data, [])
    const invalid = await client.get('/movies/search').qs({ perPage: 100 })
    invalid.assertStatus(422)
  } finally {
    await db.from('movies').whereIn('id', ids).delete()
    await db.from('genres').whereIn('id', [genre, differentGenre]).delete()
  }
})

test('imports regional metadata from an injected TMDB response and reimports without detaching local IDs', async ({ assert, client }) => {
  const key = randomUUID()
  const tmdbId = 1987654321
  const tmdbGenre = 1987654320
  const fixture = {
    id: tmdbId,
    title: `Fixture ${key}`,
    overview: 'A test synopsis.',
    release_date: '2025-03-01',
    runtime: 105,
    popularity: 42,
    vote_average: 8.5,
    poster_path: '/fixture.jpg',
    genres: [{ id: tmdbGenre, name: `Fixture ${key}` }],
    release_dates: { results: [
      { iso_3166_1: 'US', release_dates: [{ type: 3, release_date: '2025-03-01T00:00:00.000Z', certification: 'PG' }] },
      { iso_3166_1: 'MX', release_dates: [
        { type: 4, release_date: '2025-03-05T00:00:00.000Z', certification: 'C' },
        { type: 3, release_date: '2025-03-02T00:00:00.000Z', certification: 'B' },
      ] },
    ] },
    videos: { results: [
      { key: 'bad11111111', type: 'Trailer', site: 'YouTube', official: false },
      { key: 'abcDEF12345', type: 'Trailer', site: 'YouTube', official: true, iso_639_1: 'en' },
    ] },
  }
  const fakeRequest: typeof fetch = async (input, options) => {
    assert.equal(new URL(String(input)).hostname, 'api.themoviedb.org')
    assert.equal(new Headers(options?.headers).get('authorization'), 'Bearer fixture-token')
    return Response.json(fixture)
  }
  try {
    const id = await importTmdbMovie(tmdbId, (value) => fetchTmdbDetails(value, 'fixture-token', fakeRequest))
    const result = await client.get(`/movies/${id}`)
    assert.deepInclude(result.body().data, {
      id, releaseDate: '2025-03-02', classification: 'B', trailerUrl: 'https://www.youtube.com/watch?v=abcDEF12345',
      posterUrl: 'https://image.tmdb.org/t/p/w500/fixture.jpg', catalogRating: 8.5, source: 'tmdb',
    })
    const second = await importTmdbMovie(tmdbId, async () => ({ ...fixture, title: `${fixture.title} edited` }))
    assert.equal(second, id)
    const count = await db.from('movie_genres').where('movie_id', id).count('* as total').firstOrFail()
    assert.equal(Number(count.total), 1)
    await assert.rejects(async () => importTmdbMovie(tmdbId, async () => ({ id: tmdbId })))
    const retained = await client.get(`/movies/${id}`)
    assert.equal(retained.body().data.title, `${fixture.title} edited`)

    const incomplete = mapTmdbMovie({ id: tmdbId, title: 'No regional details', release_date: '2025-03-01' }, tmdbId)
    assert.isNull(incomplete.movie.release_date)
    assert.equal(incomplete.movie.release_year, 2025)
    assert.isNull(incomplete.movie.classification)
    assert.isNull(incomplete.movie.trailer_url)
  } finally {
    await db.from('movies').where('tmdb_id', tmdbId).delete()
    await db.from('genres').where('tmdb_id', tmdbGenre).delete()
  }
})
