import { randomUUID } from 'node:crypto'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import { DateTime } from 'luxon'
import User from '#models/user'
import { catalogToday } from '../../app/services/catalog.js'
import { syncCatalog, type TmdbSource } from '../../app/services/catalog_sync.js'
import {
  generateShowtimes, refreshSimulatedEvents, SIMULATED_EVENTS, SLOT_TIMES,
} from '../../app/services/simulated_programme.js'
import { utcSql } from '../../app/services/cinema.js'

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

async function member() {
  const user = await User.create({
    email: `real-${randomUUID()}@example.invalid`, displayName: 'Real catalog fixture',
    passwordHash: 'valid temporary integration password', role: 'member',
  })
  return user.id
}

test('simulated showtimes are deterministic, idempotent, venue-local, and spare booked slots', async ({ assert }) => {
  const userId = await member()
  const genres = [{ id: base + 29, name: `Programme ${base}` }]
  const ids = [base + 21, base + 22, base + 23]
  const playing = (await db.from('movies').where('listing', 'now_playing').select('id')).map((row) => row.id)
  try {
    await db.from('movies').whereIn('id', playing).update({ listing: null })
    await syncCatalog(fakeSource([ids[0], ids[1]], [], (id) => film(id, genres), genres), { pages: 1, region: 'MX', log: quiet })
    const [a, b] = (await db.from('movies').whereIn('tmdb_id', [ids[0], ids[1]]).orderBy('tmdb_id')).map((row) => row.id)
    const first = await generateShowtimes(3)
    assert.isAbove(first.created, 0)
    assert.equal(first.films, 2)
    const list = async () => db.from('showtimes as s').join('rooms as r', 'r.id', 's.room_id').join('cinemas as c', 'c.id', 'r.cinema_id')
      .where('s.seed_key', 'like', 'sim:%').orderBy('s.seed_key').select('s.id', 's.seed_key', 's.movie_id', 's.starts_at', 'c.time_zone')
    const rows = await list()
    assert.isAbove(rows.length, 0)
    for (const row of rows) {
      assert.include([a, b], row.movie_id)
      const local = DateTime.fromSQL(row.starts_at, { zone: 'utc' }).setZone(row.time_zone).toFormat('HH:mm')
      assert.include(SLOT_TIMES, local)
    }
    assert.equal((await generateShowtimes(3)).created, 0)
    assert.deepEqual((await list()).map((row) => [row.seed_key, row.movie_id]), rows.map((row) => [row.seed_key, row.movie_id]))

    // Book one slot, then replace the programme: only unbooked slots change.
    const bookedRow = rows[rows.length - 1]!
    await db.table('reservations').insert({ user_id: userId, showtime_id: bookedRow.id, created_at: utcSql(DateTime.utc()) })
    await db.from('movies').whereIn('id', [a, b]).update({ listing: null })
    await syncCatalog(fakeSource([ids[2]], [], (id) => film(id, genres), genres), { pages: 1, region: 'MX', log: quiet })
    const [c] = (await db.from('movies').where('tmdb_id', ids[2])).map((row) => row.id)
    const replaced = await generateShowtimes(3)
    assert.isAbove(replaced.removed, 0)
    const after = await list()
    assert.equal(after.find((row) => row.id === bookedRow.id)!.movie_id, bookedRow.movie_id)
    for (const row of after) if (row.id !== bookedRow.id) assert.equal(row.movie_id, c)
  } finally {
    await db.from('reservations').where('user_id', userId).delete()
    await wipe(ids, [base + 29])
    await db.from('movies').whereIn('id', playing).update({ listing: 'now_playing' })
    await db.from('users').where('id', userId).delete()
  }
})

test('simulated events name no film and refresh idempotently', async ({ assert }) => {
  await refreshSimulatedEvents()
  await refreshSimulatedEvents()
  for (const item of SIMULATED_EVENTS) {
    const rows = await db.from('events').where('seed_key', item.key)
    assert.lengthOf(rows, 1)
    assert.include(rows[0].description, 'Simulated event')
    assert.isTrue(DateTime.fromSQL(rows[0].starts_at, { zone: 'utc' }) > DateTime.utc())
  }
})

