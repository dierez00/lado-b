import { randomUUID } from 'node:crypto'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import User from '#models/user'
import { syncRadioProgram } from '../../app/services/radio_program.js'

async function account() {
  const user = await User.create({
    email: `discovery-${randomUUID()}@example.invalid`,
    displayName: 'Discovery fixture',
    passwordHash: 'valid temporary integration password',
    role: 'member',
  })
  const token = await User.accessTokens.create(user)
  return { id: user.id, bearer: `Bearer ${token.value!.release()}` }
}

test('radio exposes an ordered public program, transcript-only fallback, and movie soundtrack notes', async ({ client, assert }) => {
  const key = randomUUID()
  const [genreId] = await db.table('genres').insert({ name: `Radio ${key}` })
  const [stationId] = await db.table('radio_stations').insert({
    slug: `radio-${key}`, name: 'Test Radio', frequency: '100.1', tagline: 'A fictional station.', genre_id: genreId,
  })
  const [movieId] = await db.table('movies').insert({ title: 'Test Film' })
  const [soundtrackId] = await db.table('soundtracks').insert({
    slug: `score-${key}`, title: 'A fictional score', credit: 'Demo composer',
  })
  try {
    await db.table('movie_soundtracks').insert({ movie_id: movieId, soundtrack_id: soundtrackId })
    await db.table('radio_segments').multiInsert([
      { station_id: stationId, position: 2, title: 'Second', transcript: 'A transcript-only fallback.', asset_key: null },
      { station_id: stationId, position: 1, title: 'First', transcript: 'Listen to the story.', asset_key: 'orbital-intro', movie_id: movieId, soundtrack_id: soundtrackId },
    ])

    const stations = await client.get('/radio/stations')
    stations.assertStatus(200)
    assert.deepInclude(stations.body().data.find((item: { id: number }) => item.id === stationId), {
      frequency: '100.1', genre: { id: genreId, name: `Radio ${key}` },
    })
    const program = await client.get(`/radio/stations/${stationId}/program`)
    program.assertStatus(200)
    const { segments } = program.body().data
    assert.deepEqual(segments.map((item: { position: number }) => item.position), [1, 2])
    assert.deepInclude(segments[0], {
      title: 'First', transcript: 'Listen to the story.', assetKey: 'orbital-intro',
      movie: { id: movieId, title: 'Test Film' },
      soundtrack: { id: soundtrackId, title: 'A fictional score', credit: 'Demo composer' },
    })
    assert.deepInclude(segments[1], { assetKey: null, movie: null, transcript: 'A transcript-only fallback.' })
    const score = await client.get(`/movies/${movieId}/soundtracks`)
    assert.deepEqual(score.body(), { data: [{ id: soundtrackId, title: 'A fictional score', credit: 'Demo composer' }] })
    ;(await client.get('/radio/stations/4294967295/program')).assertStatus(404)
    ;(await client.get('/movies/4294967295/soundtracks')).assertStatus(404)

    await db.from('movies').where('id', movieId).delete()
    const retained = await client.get(`/radio/stations/${stationId}/program`)
    assert.deepInclude(retained.body().data.segments[0], { movie: null, transcript: 'Listen to the story.' })
  } finally {
    await db.from('radio_stations').where('id', stationId).delete()
    await db.from('movies').where('id', movieId).delete()
    await db.from('soundtracks').where('id', soundtrackId).delete()
    await db.from('genres').where('id', genreId).delete()
  }
})

test('recommendations use exact scores, shared positive explanations, station themes and only caller data', async ({ client, assert }) => {
  const key = randomUUID()
  const [c] = await db.table('genres').insert({ name: `Cold ${key}` })
  const [a] = await db.table('genres').insert({ name: `Signal ${key}` })
  const [b] = await db.table('genres').insert({ name: `Drama ${key}` })
  const first = await account()
  const other = await account()
  const cold = await account()
  const [stationId] = await db.table('radio_stations').insert({
    slug: `rank-${key}`, name: 'Theme station', frequency: '97.9', tagline: 'Theme only.', genre_id: a,
  })
  const movies: number[] = []
  async function movie(title: string, popularity: number, genres: number[]) {
    const [id] = await db.table('movies').insert({ title: `${title} ${key}`, popularity })
    movies.push(id)
    await db.table('movie_genres').multiInsert(genres.map((genreId) => ({ movie_id: id, genre_id: genreId })))
    return id
  }
  type Result = { movie: { id: number }, score: number | null, reason: null | { kind: string, genre: { id: number } } }
  try {
    const favoriteA = await movie('Saved A', 200, [a])
    const favoriteB = await movie('Also saved A', 199, [a])
    const dislikedA = await movie('Low A', 198, [a])
    const dislikedC = await movie('Low C', 197, [c])
    const otherDislikedC = await movie('Another low C', 196, [c])
    const likedB = await movie('Rated B', 195, [b])
    const top = await movie('Shared A and B', 10, [a, b])
    const tieFirst = await movie('First tie in A', 30, [a])
    const tieSecond = await movie('Second tie in A', 30, [a])
    const lowerA = await movie('Lower popularity in A', 20, [a])
    const netFour = await movie('A and disliked C', 100, [a, c])
    const dramaOnly = await movie('Pure B', 120, [b])
    const netOne = await movie('Canceled C must not explain B', 140, [c, b])
    await movie('No positive signal', 500, [c])

    await db.table('user_preferences').multiInsert([
      { user_id: first.id, genre_id: a }, { user_id: first.id, genre_id: c },
      { user_id: other.id, genre_id: b },
    ])
    await db.table('favorites').multiInsert([favoriteA, favoriteB].map((movieId) => ({
      user_id: first.id, movie_id: movieId,
    })))
    await db.table('reviews').multiInsert([
      { id: dislikedA, rating: 1 }, { id: dislikedC, rating: 1 },
      { id: otherDislikedC, rating: 1 }, { id: likedB, rating: 5 },
    ].map((review) => ({ user_id: first.id, movie_id: review.id, rating: review.rating, body: 'Fixture review' })))

    ;(await client.get('/recommendations')).assertStatus(401)
    ;(await client.get('/recommendations').header('Authorization', first.bearer).qs({ stationId: 'bad' })).assertStatus(422)
    ;(await client.get('/recommendations').header('Authorization', first.bearer).qs({ stationId: 4294967295 })).assertStatus(404)
    const results = await client.get('/recommendations').header('Authorization', first.bearer).qs({ userId: other.id })
    results.assertStatus(200)
    results.assertHeader('cache-control', 'no-store')
    const data = results.body().data
    assert.equal(data.mode, 'personalized')
    assert.deepEqual((data.items as Result[]).map((item) => [item.movie.id, item.score]), [
      [top, 7], [tieFirst, 5], [tieSecond, 5], [lowerA, 5], [netFour, 4], [dramaOnly, 2], [netOne, 1],
    ])
    assert.deepInclude(data.items[0].reason, { kind: 'preference', genre: { id: a, name: `Signal ${key}` } })
    assert.deepInclude(data.items[6].reason, { kind: 'review', genre: { id: b, name: `Drama ${key}` } })

    const narrowed = await client.get('/recommendations').header('Authorization', first.bearer).qs({ stationId })
    assert.equal(narrowed.body().data.stationId, stationId)
    assert.deepEqual((narrowed.body().data.items as Result[]).map((item) => item.movie.id), [top, tieFirst, tieSecond, lowerA, netFour])
    const second = await client.get('/recommendations').header('Authorization', other.bearer)
    assert.equal(second.body().data.mode, 'personalized')
    assert.deepEqual((second.body().data.items as Result[]).map((item) => [item.movie.id, item.score]), [
      [likedB, 3], [netOne, 3], [dramaOnly, 3], [top, 3],
    ])

    const noSignals = await client.get('/recommendations').header('Authorization', cold.bearer).qs({ stationId })
    assert.equal(noSignals.body().data.mode, 'popular')
    assert.equal(noSignals.body().data.items[0].movie.id, favoriteA)
    assert.isNull(noSignals.body().data.items[0].reason)
    assert.isNull(noSignals.body().data.items[0].score)
    await db.table('reviews').insert({ user_id: cold.id, movie_id: dislikedA, rating: 1, body: 'Negative taste signal' })
    const noMatch = await client.get('/recommendations').header('Authorization', cold.bearer).qs({ stationId })
    assert.equal(noMatch.body().data.mode, 'personalized')
    assert.deepEqual(noMatch.body().data.items, [])
  } finally {
    await db.from('radio_stations').where('id', stationId).delete()
    if (movies.length) await db.from('movies').whereIn('id', movies).delete()
    await db.from('users').whereIn('id', [first.id, other.id, cold.id]).delete()
    await db.from('genres').whereIn('id', [a, b, c]).delete()
  }
})

test('radio lists active streams by priority and the bundled stations use HTTPS providers', async ({ client, assert }) => {
  const key = randomUUID()
  await db.transaction((trx) => syncRadioProgram(trx))
  const [genreId] = await db.table('genres').insert({ name: `Streams ${key}` })
  const [stationId] = await db.table('radio_stations').insert({
    slug: `streams-${key}`, name: 'Stream Radio', frequency: '101.1', tagline: 'Fictional.', genre_id: genreId,
  })
  try {
    await db.table('radio_streams').multiInsert([
      { station_id: stationId, provider: 'Backup', stream_url: 'https://b.example.invalid/live', homepage_url: 'https://b.example.invalid/', priority: 2, active: true },
      { station_id: stationId, provider: 'Primary', stream_url: 'https://a.example.invalid/live', homepage_url: 'https://a.example.invalid/', priority: 1, active: true },
      { station_id: stationId, provider: 'Retired', stream_url: 'https://c.example.invalid/live', homepage_url: 'https://c.example.invalid/', priority: 3, active: false },
    ])
    const stations = await client.get('/radio/stations')
    const listed = stations.body().data.find((item: { id: number }) => item.id === stationId)
    assert.deepEqual(listed.streams.map((item: { provider: string }) => item.provider), ['Primary', 'Backup'])
    assert.deepEqual(listed.streams[0], {
      provider: 'Primary', streamUrl: 'https://a.example.invalid/live', homepageUrl: 'https://a.example.invalid/',
    })
    const program = await client.get(`/radio/stations/${stationId}/program`)
    assert.lengthOf(program.body().data.station.streams, 2)

    const bundled = stations.body().data.filter((item: { slug: string }) => ['orbital', 'after-dark', 'house-lights'].includes(item.slug))
    assert.lengthOf(bundled, 3)
    for (const station of bundled) {
      assert.isAtLeast(station.streams.length, 2)
      for (const stream of station.streams) {
        assert.match(stream.streamUrl, /^https:\/\//)
        assert.match(stream.homepageUrl, /^https:\/\//)
      }
    }
  } finally {
    await db.from('radio_stations').where('id', stationId).delete()
    await db.from('genres').where('id', genreId).delete()
  }
})
