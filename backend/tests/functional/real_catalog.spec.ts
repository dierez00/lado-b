import { randomUUID } from 'node:crypto'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import { DateTime } from 'luxon'
import User from '#models/user'
import { catalogToday } from '../../app/services/catalog.js'
import {
  createSampleSource, createTmdbClient, syncCatalog, type TmdbList, type TmdbSource,
} from '../../app/services/catalog_sync.js'
import { retireFictionalCatalog, retireFictionalIfReplaced } from '../../app/services/fictional_catalog.js'
import { mapTmdbMovie, pickTrailer } from '../../app/services/tmdb.js'
import { utcSql } from '../../app/services/cinema.js'
import { createVenue, preserveCatalog } from '../helpers/catalog.js'

const quiet = { info() {}, warning() {} }
const base = 1987650000 + Math.floor(Math.random() * 5000) * 10

function film(id: number, genres: { id: number, name: string }[], days = -10) {
  const day = catalogToday().plus({ days }).toISODate()!
  return {
    id, title: `Real catalog ${id}`, overview: 'A synopsis.', runtime: 100, popularity: 10 + (id % 7),
    vote_average: 7.5, poster_path: '/poster.jpg', genres,
    release_dates: { results: [{ iso_3166_1: 'MX', release_dates: [{ type: 3, release_date: `${day}T00:00:00.000Z`, certification: 'B' }] }] },
    videos: { results: [] },
  }
}

function fakeSource(nowPlaying: number[], upcoming: number[], details: (id: number) => unknown,
  genres = [{ id: base + 9, name: `Genre ${base}` }]): TmdbSource {
  return {
    label: 'fake',
    nowPlaying: async () => ({ ids: nowPlaying, totalPages: 1 }),
    upcoming: async () => ({ ids: upcoming, totalPages: 1 }),
    genres: async () => genres,
    details: async (id) => details(id),
  }
}

async function wipe(tmdbIds: number[], genreTmdbIds: number[] = []) {
  const ids = (await db.from('movies').whereIn('tmdb_id', tmdbIds).select('id')).map((row) => row.id)
  if (ids.length > 0) {
    await db.from('showtimes').whereIn('movie_id', ids).delete()
    await db.from('notifications').where('kind', 'release').whereIn('source_id', ids).delete()
    await db.from('movies').whereIn('id', ids).delete()
  }
  if (genreTmdbIds.length > 0) await db.from('genres').whereIn('tmdb_id', genreTmdbIds).delete()
}

test('catalog sync is idempotent, marks the lists, and adopts an older local genre by name', async ({ assert }) => {
  const ids = [base + 1, base + 2, base + 3]
  const key = randomUUID()
  const [oldGenre] = await db.table('genres').insert({ name: `sci ${key}` })
  const genres = [{ id: base + 8, name: `Sci ${key}` }, { id: base + 9, name: `Fresh ${key}` }]
  const source = fakeSource([ids[0], ids[1]], [ids[2]], (id) => film(id, genres, id === ids[2] ? 20 : -10), genres)
  try {
    const first = await syncCatalog(source, { pages: 1, region: 'MX', log: quiet })
    assert.equal(first.imported, 3)
    assert.deepEqual(first.failed, [])
    const rows = await db.from('movies').whereIn('tmdb_id', ids).orderBy('tmdb_id')
    const snapshot = rows.map((row) => [row.id, row.tmdb_id, row.listing, row.poster_url, row.classification])
    assert.deepEqual(snapshot.map((row) => row[2]), ['now_playing', 'now_playing', 'upcoming'])
    assert.equal(snapshot[0]![3], 'https://image.tmdb.org/t/p/w500/poster.jpg')
    assert.equal(snapshot[0]![4], 'B')

    // The older row keeps its id (user preferences) and gains the TMDB id and canonical name.
    const adopted = await db.from('genres').where('id', oldGenre).firstOrFail()
    assert.equal(adopted.tmdb_id, base + 8)
    assert.equal(adopted.name, `Sci ${key}`)
    assert.equal((await db.from('genres').where('tmdb_id', base + 9)).length, 1)
    const links = await db.from('movie_genres').where('movie_id', rows[0].id)
    assert.sameMembers(links.map((row) => row.genre_id), [oldGenre, (await db.from('genres').where('tmdb_id', base + 9).firstOrFail()).id])

    const second = await syncCatalog(source, { pages: 1, region: 'MX', log: quiet })
    assert.equal(second.imported, 3)
    const again = await db.from('movies').whereIn('tmdb_id', ids).orderBy('tmdb_id')
    assert.deepEqual(again.map((row) => row.id), rows.map((row) => row.id))
    assert.equal((await db.from('movie_genres').where('movie_id', rows[0].id)).length, 2)
    assert.equal((await db.from('genres').where('tmdb_id', base + 8)).length, 1)

    // A film that leaves both lists is unlisted, not deleted.
    const third = await syncCatalog(fakeSource([ids[0]], [], (id) => film(id, genres), genres), { pages: 1, region: 'MX', log: quiet })
    assert.isAtLeast(third.unlisted, 2)
    const final = await db.from('movies').whereIn('tmdb_id', ids).orderBy('tmdb_id')
    assert.deepEqual(final.map((row) => row.listing), ['now_playing', null, null])
  } finally {
    await wipe(ids)
    await db.from('genres').whereIn('tmdb_id', [base + 8, base + 9]).delete()
    await db.from('genres').where('id', oldGenre).delete()
  }
}).setup(preserveCatalog)

test('a film that fails to download is skipped and keeps its previous listing', async ({ assert }) => {
  const ids = [base + 11, base + 12]
  const genres = [{ id: base + 19, name: `Skip ${base}` }]
  try {
    await syncCatalog(fakeSource(ids, [], (id) => film(id, genres), genres), { pages: 1, region: 'MX', log: quiet })
    const warnings: string[] = []
    const broken = fakeSource([], [ids[0]], (id) => {
      if (id === ids[0]) throw new Error('boom')
      return film(id, genres)
    }, genres)
    const summary = await syncCatalog(broken, { pages: 1, region: 'MX', log: { info() {}, warning: (m) => warnings.push(m) } })
    assert.deepEqual(summary.failed, [ids[0]])
    assert.match(warnings[0]!, /Skipped TMDB/)
    const rows = await db.from('movies').whereIn('tmdb_id', ids).orderBy('tmdb_id')
    // The failed film stays as it was; the one missing from the lists is unlisted.
    assert.deepEqual(rows.map((row) => row.listing), ['now_playing', null])
  } finally {
    await wipe(ids, [base + 19])
  }
}).setup(preserveCatalog)

test('trailer choice prefers an official YouTube Trailer, then an official Teaser, newest English first', async ({ assert }) => {
  const clip = (key: string, type: string, extra: Record<string, unknown> = {}) =>
    ({ key, type, site: 'YouTube', official: true, iso_639_1: 'en', published_at: '2026-01-01T00:00:00Z', ...extra })
  assert.equal(pickTrailer([clip('teaser00001', 'Teaser'), clip('trailer0001', 'Trailer')]), 'trailer0001')
  assert.equal(pickTrailer([clip('teaser00001', 'Teaser'), clip('clip0000001', 'Clip')]), 'teaser00001')
  assert.equal(pickTrailer([
    clip('older000001', 'Trailer', { published_at: '2025-01-01T00:00:00Z' }),
    clip('newer000001', 'Trailer', { published_at: '2026-06-01T00:00:00Z' }),
    clip('spanish0001', 'Trailer', { iso_639_1: 'es', published_at: '2026-09-01T00:00:00Z' }),
  ]), 'newer000001')
  assert.isNull(pickTrailer([clip('unofficial01', 'Trailer', { official: false }), clip('vimeo000001', 'Trailer', { site: 'Vimeo' })]))
  assert.isNull(pickTrailer(undefined))
  const mapped = mapTmdbMovie({ ...film(7, []), videos: { results: [clip('trailer0001', 'Trailer')] } }, 7)
  assert.equal(mapped.movie.trailer_url, 'https://www.youtube.com/watch?v=trailer0001')
})

test('the TMDB client retries 429 with Retry-After and backoff, never retries a bad token, and hides the token', async ({ assert }) => {
  const sleeps: number[] = []
  const sleep = async (ms: number) => { sleeps.push(ms) }
  const urls: string[] = []
  let calls = 0
  const limited: typeof fetch = async (input) => {
    urls.push(String(input))
    calls++
    if (calls === 1) return new Response('{}', { status: 429, headers: { 'retry-after': '2' } })
    if (calls === 2) return new Response('{}', { status: 503 })
    return Response.json({ results: [{ id: 5 }, { id: 'x' }], total_pages: 3 })
  }
  const client = createTmdbClient({ token: 'secret-token', region: 'MX', language: 'en-US', request: limited, sleep })
  const page = await client.nowPlaying(2)
  assert.deepEqual(page, { ids: [5], totalPages: 3 })
  assert.deepEqual(sleeps, [2000, 1000])
  const url = new URL(urls[0]!)
  assert.equal(url.pathname, '/3/movie/now_playing')
  assert.equal(url.searchParams.get('region'), 'MX')
  assert.equal(url.searchParams.get('page'), '2')

  const alwaysLimited: typeof fetch = async () => new Response('{}', { status: 429 })
  sleeps.length = 0
  const stuck = createTmdbClient({ token: 'secret-token', region: 'MX', language: 'en-US', request: alwaysLimited, sleep, maxAttempts: 3 })
  await assert.rejects(() => stuck.details(1), /HTTP 429/)
  assert.lengthOf(sleeps, 2)

  let denied = 0
  const unauthorized: typeof fetch = async () => { denied++; return new Response('{}', { status: 401 }) }
  const bad = createTmdbClient({ token: 'secret-token', region: 'MX', language: 'en-US', request: unauthorized, sleep })
  try {
    await bad.genres()
    assert.fail('expected a rejection')
  } catch (error) {
    assert.match((error as Error).message, /rejected the access token/)
    assert.notInclude((error as Error).message, 'secret-token')
  }
  assert.equal(denied, 1)
})

/** The same films under other TMDB IDs, so cleaning up never deletes a loaded sample. */
function shifted(source: TmdbSource, offset: number): TmdbSource {
  const move = (list: TmdbList) => ({ ...list, ids: list.ids.map((id) => id + offset) })
  return {
    ...source,
    nowPlaying: async (page) => move(await source.nowPlaying(page)),
    upcoming: async (page) => move(await source.upcoming(page)),
    details: async (id) => ({ ...await source.details(id - offset) as object, id }),
  }
}

test('the bundled sample is TMDB-shaped, rebased to today, and syncs idempotently', async ({ assert }) => {
  const source = shifted(createSampleSource(), 1900000000)
  const today = catalogToday().toISODate()!
  const playing = (await source.nowPlaying(1)).ids
  const upcoming = (await source.upcoming(1)).ids
  assert.isAbove(playing.length, 3)
  assert.isAbove(upcoming.length, 0)
  for (const id of playing) assert.isTrue(mapTmdbMovie(await source.details(id), id).movie.release_date! <= today)
  for (const id of upcoming) assert.isTrue(mapTmdbMovie(await source.details(id), id).movie.release_date! > today)
  const all = [...playing, ...upcoming]
  try {
    await syncCatalog(source, { pages: 1, region: 'MX', log: quiet })
    const first = await db.from('movies').whereIn('tmdb_id', all).orderBy('tmdb_id')
    await syncCatalog(source, { pages: 1, region: 'MX', log: quiet })
    const second = await db.from('movies').whereIn('tmdb_id', all).orderBy('tmdb_id')
    assert.lengthOf(first, all.length)
    assert.deepEqual(second.map((row) => row.id), first.map((row) => row.id))
    // The canonical genre list keeps the older local name mapping.
    const scifi = await db.from('genres').where('tmdb_id', 878).firstOrFail()
    assert.equal(scifi.name, 'Science Fiction')
  } finally {
    await wipe(all)
  }
}).setup(preserveCatalog)

async function member() {
  const user = await User.create({
    email: `real-${randomUUID()}@example.invalid`, displayName: 'Real catalog fixture',
    passwordHash: 'valid temporary integration password', role: 'member',
  })
  return user.id
}

test('retiring the fictional films keeps reservations, removes the rest, and hides retained films', async ({ client, assert }) => {
  const userId = await member()
  const [free] = await db.table('movies').insert({ title: 'Signal at Midnight', release_date: '2020-01-01' })
  const [booked] = await db.table('movies').insert({ title: 'Orbit No. 7', release_date: '2020-01-01' })
  const venue = await createVenue()
  const future = utcSql(DateTime.utc().plus({ days: 40 }))
  const [freeShow] = await db.table('showtimes').insert({ movie_id: free, room_id: venue.roomId, starts_at: future, published: true })
  const [bookedShow] = await db.table('showtimes').insert({ movie_id: booked, room_id: venue.roomId, starts_at: utcSql(DateTime.utc().plus({ days: 41 })), published: true })
  const [spareShow] = await db.table('showtimes').insert({ movie_id: booked, room_id: venue.roomId, starts_at: utcSql(DateTime.utc().plus({ days: 42 })), published: true })
  const [reservation] = await db.table('reservations').insert({ user_id: userId, showtime_id: bookedShow, created_at: utcSql(DateTime.utc()) })
  await db.table('favorites').insert({ user_id: userId, movie_id: free })
  const slug = `fictional-${randomUUID()}`
  const [score] = await db.table('soundtracks').insert({ slug, title: 'Old score', credit: 'Fictional score credit: Someone' })
  await db.table('movie_soundtracks').insert({ movie_id: booked, soundtrack_id: score })
  const [event] = await db.table('events').insert({
    seed_key: 'shortwave', title: 'Old fictional event', description: 'x', type: 'festival',
    starts_at: future, venue: 'Lumen Cinema',
  }).catch(async () => [(await db.from('events').where('seed_key', 'shortwave').firstOrFail()).id])
  try {
    const summary = await retireFictionalCatalog()
    assert.equal(summary.deleted, 1)
    assert.equal(summary.retained, 1)
    assert.equal(summary.favoritesRemoved, 1)
    assert.isAtLeast(summary.showtimesRemoved, 2)
    assert.isAtLeast(summary.soundtracksRemoved, 1)
    assert.isAtLeast(summary.eventsRemoved, 1)

    assert.isNull(await db.from('movies').where('id', free).first())
    assert.isNull(await db.from('showtimes').where('id', freeShow).first())
    assert.isNull(await db.from('events').where('id', event).first())
    assert.isNull(await db.from('soundtracks').where('id', score).first())
    const kept = await db.from('movies').where('id', booked).firstOrFail()
    assert.isNotNull(kept.retired_at)
    assert.isNotNull(await db.from('reservations').where('id', reservation).first())
    assert.isNotNull(await db.from('showtimes').where('id', bookedShow).first())
    assert.isNull(await db.from('showtimes').where('id', spareShow).first())
    assert.isEmpty(await db.from('movie_soundtracks').where('movie_id', booked))

    const search = await client.get('/movies/search').qs({ q: 'Orbit No. 7' })
    assert.notInclude(search.body().data.map((item: { id: number }) => item.id), booked)
    const again = await retireFictionalCatalog()
    assert.equal(again.deleted, 0)
    assert.equal(again.showtimesRemoved, 0)
  } finally {
    await venue.remove()
    await db.from('movies').whereIn('id', [free, booked]).delete()
    await db.from('users').where('id', userId).delete()
  }
})

test('ON AIR segments feature real films of the station genre without score credits', async ({ client, assert }) => {
  const key = randomUUID()
  const [genre] = await db.table('genres').insert({ name: `Air ${key}` })
  const [station] = await db.table('radio_stations').insert({
    slug: `air-${key}`, name: 'Air', frequency: '99.9', tagline: 'Test.', genre_id: genre,
  })
  const [top] = await db.table('movies').insert({ title: `Top ${key}`, tmdb_id: base + 41, listing: 'now_playing', popularity: 90 })
  const [other] = await db.table('movies').insert({ title: `Other ${key}`, tmdb_id: base + 42, listing: 'now_playing', popularity: 50 })
  const [hidden] = await db.table('movies').insert({ title: `Hidden ${key}`, tmdb_id: base + 43, listing: 'now_playing', popularity: 99, retired_at: utcSql(DateTime.utc()) })
  await db.table('movie_genres').multiInsert([top, other, hidden].map((movie) => ({ movie_id: movie, genre_id: genre })))
  await db.table('radio_segments').multiInsert([
    { station_id: station, position: 1, title: 'One', transcript: 'Start with {film}.', feature_by_genre: true },
    { station_id: station, position: 2, title: 'Two', transcript: 'Then {film}.', feature_by_genre: true },
    { station_id: station, position: 3, title: 'Three', transcript: 'Again {film}.', feature_by_genre: true },
    { station_id: station, position: 4, title: 'Plain', transcript: 'No film here.' },
  ])
  try {
    const segments = (await client.get(`/radio/stations/${station}/program`)).body().data.segments
    assert.deepEqual(segments.map((item: { transcript: string }) => item.transcript), [
      `Start with Top ${key}.`, `Then Other ${key}.`, `Again Top ${key}.`, 'No film here.',
    ])
    assert.deepEqual(segments[0].movie, { id: top, title: `Top ${key}` })
    assert.isNull(segments[0].soundtrack)
    assert.isNull(segments[3].movie)

    await db.from('movie_genres').where('genre_id', genre).delete()
    const empty = (await client.get(`/radio/stations/${station}/program`)).body().data.segments[0]
    assert.equal(empty.transcript, 'Start with the film of the week.')
    assert.isNull(empty.movie)
  } finally {
    await db.from('radio_stations').where('id', station).delete()
    await db.from('movies').whereIn('id', [top, other, hidden]).delete()
    await db.from('genres').where('id', genre).delete()
  }
})

test('seeding never retires the fictional films before a real catalog exists', async ({ assert }) => {
  const [placeholder] = await db.table('movies').insert({ title: 'Under the Salt Sky', release_date: '2020-01-01' })
  try {
    const skipped = await retireFictionalIfReplaced(async () => false)
    assert.isNull(skipped)
    assert.isNotNull(await db.from('movies').where('id', placeholder).first())

    const done = await retireFictionalIfReplaced(async () => true)
    assert.isNotNull(done)
    assert.isNull(await db.from('movies').where('id', placeholder).first())
  } finally {
    await db.from('movies').where('id', placeholder).delete()
  }
})
