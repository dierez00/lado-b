import { randomUUID } from 'node:crypto'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import User from '#models/user'
import { catalogToday } from '../../app/services/catalog.js'
import { importTmdbMovie } from '../../app/services/tmdb.js'

async function member(role: 'member' | 'admin' = 'member') {
  const user = await User.create({
    email: `engagement-${randomUUID()}@example.invalid`,
    displayName: role === 'admin' ? 'Event curator' : 'Public reviewer',
    passwordHash: 'test-only valid password',
    role,
  })
  const token = await User.accessTokens.create(user)
  return { id: user.id, authorization: `Bearer ${token.value!.release()}` }
}

test('favorites are private, idempotent, and protected against another member deleting them', async ({ client, assert }) => {
  const owner = await member()
  const other = await member()
  const [movieId] = await db.table('movies').insert({ title: 'Favorite fixture' })
  try {
    const guest = await client.get('/favorites')
    guest.assertStatus(401)
    const saved = await client.post('/favorites')
      .header('Authorization', owner.authorization).json({ movieId, userId: other.id })
    saved.assertStatus(201)
    const id = saved.body().data.id
    const duplicate = await client.post('/favorites')
      .header('Authorization', owner.authorization).json({ movieId })
    duplicate.assertStatus(200)
    assert.equal(duplicate.body().data.id, id)
    const privateRead = await client.get('/favorites').header('Authorization', other.authorization)
    assert.deepEqual(privateRead.body().data, [])
    const forbiddenDelete = await client.delete(`/favorites/${id}`).header('Authorization', other.authorization)
    forbiddenDelete.assertStatus(404)
    const owned = await client.get('/favorites').header('Authorization', owner.authorization).qs({ movieId })
    assert.lengthOf(owned.body().data, 1)
    assert.equal(owned.body().data[0].movie.id, movieId)
    const deleted = await client.delete(`/favorites/${id}`).header('Authorization', owner.authorization)
    deleted.assertStatus(204)
    const cleared = await client.get('/favorites').header('Authorization', owner.authorization)
    assert.deepEqual(cleared.body().data, [])
  } finally {
    await db.from('movies').where('id', movieId).delete()
    await db.from('users').whereIn('id', [owner.id, other.id]).delete()
  }
})

test('only one review can be written per person and movie, with a validated public projection', async ({ client, assert }) => {
  const author = await member()
  const [movieId] = await db.table('movies').insert({ title: 'Review fixture' })
  try {
    const data = { movieId, body: 'A precise and unusual score.', rating: 4 }
    const guest = await client.post('/reviews').json(data)
    guest.assertStatus(401)
    const invalid = await client.post('/reviews').header('Authorization', author.authorization).json({ ...data, rating: 6 })
    invalid.assertStatus(422)
    const created = await client.post('/reviews').header('Authorization', author.authorization).json(data)
    created.assertStatus(201)
    const duplicate = await client.post('/reviews').header('Authorization', author.authorization).json({ ...data, rating: 2 })
    duplicate.assertStatus(409)
    const result = await client.get(`/movies/${movieId}/reviews`).qs({ page: 1, perPage: 1 })
    result.assertStatus(200)
    assert.deepEqual(result.body(), {
      data: [{ displayName: 'Public reviewer', rating: 4, body: data.body }],
      meta: { page: 1, perPage: 1, total: 1 },
    })
  } finally {
    await db.from('movies').where('id', movieId).delete()
    await db.from('users').where('id', author.id).delete()
  }
})

test('event publication requires admin and repeated publish/read does not duplicate or leak state', async ({ client, assert }) => {
  const curator = await member('admin')
  const viewer = await member()
  const payload = {
    title: `Festival ${randomUUID()}`,
    description: 'A fictional evening of films.',
    type: 'festival',
    venue: 'The test venue',
    startsAt: '2030-06-05T19:00:00-06:00',
  }
  let eventId: number | undefined
  try {
    const guest = await client.get('/notifications')
    guest.assertStatus(401)
    const denied = await client.post('/events').header('Authorization', viewer.authorization).json(payload)
    denied.assertStatus(403)
    const noZone = await client.post('/events').header('Authorization', curator.authorization)
      .json({ ...payload, startsAt: '2030-06-05T19:00:00' })
    noZone.assertStatus(422)
    const publication = await client.post('/events').header('Authorization', curator.authorization).json(payload)
    publication.assertStatus(201)
    eventId = publication.body().data.id
    const event = await client.get(`/events/${eventId}`)
    assert.deepInclude(event.body().data, {
      id: eventId, title: payload.title, startsAt: '2030-06-06T01:00:00.000Z',
    })
    const program = await client.get('/events')
    assert.isTrue(program.body().data.some((item: { id: number }) => item.id === eventId))

    const initial = await client.get('/notifications').header('Authorization', viewer.authorization)
    const announcement = initial.body().data.find((item: { kind: string; sourceId: number }) =>
      item.kind === 'event' && item.sourceId === eventId)
    assert.isFalse(announcement.read)
    const sameTime = await client.post('/events').header('Authorization', curator.authorization)
      .json({ ...payload, startsAt: '2030-06-06T01:00:00Z' })
    sameTime.assertStatus(200)
    assert.equal(sameTime.body().data.id, eventId)
    for (let attempt = 0; attempt < 2; attempt++) {
      const read = await client.patch(`/notifications/${announcement.id}`)
        .header('Authorization', viewer.authorization).json({ userId: curator.id })
      read.assertStatus(204)
    }
    const viewerInbox = await client.get('/notifications').header('Authorization', viewer.authorization)
    const curatorInbox = await client.get('/notifications').header('Authorization', curator.authorization)
    const seen = viewerInbox.body().data.filter((item: { id: number }) => item.id === announcement.id)
    assert.lengthOf(seen, 1)
    assert.isTrue(seen[0].read)
    assert.isFalse(curatorInbox.body().data.find((item: { id: number }) => item.id === announcement.id).read)
    const rows = await db.from('notification_reads').where('notification_id', announcement.id)
    assert.deepEqual(rows.map(({ user_id }) => user_id), [viewer.id])
  } finally {
    if (eventId !== undefined) {
      await db.from('notifications').where({ kind: 'event', source_id: eventId }).delete()
      await db.from('events').where('id', eventId).delete()
    }
    await db.from('users').whereIn('id', [curator.id, viewer.id]).delete()
  }
})

test('reimporting a dated release refreshes the same announcement and preserves read state', async ({ client, assert }) => {
  const viewer = await member()
  const tmdbId = 1987654319
  const date = catalogToday().plus({ days: 2 }).toISODate()
  const fixture = {
    id: tmdbId,
    title: 'Upcoming fixture',
    release_dates: { results: [
      { iso_3166_1: 'MX', release_dates: [{ type: 3, release_date: `${date}T00:00:00Z` }] },
    ] },
  }
  let movieId: number | undefined
  try {
    movieId = await importTmdbMovie(tmdbId, async () => fixture)
    const first = await db.from('notifications').where({ kind: 'release', source_id: movieId }).firstOrFail()
    const read = await client.patch(`/notifications/${first.id}`).header('Authorization', viewer.authorization)
    read.assertStatus(204)
    await importTmdbMovie(tmdbId, async () => ({ ...fixture, title: 'Updated release fixture' }))
    const rows = await db.from('notifications').where({ kind: 'release', source_id: movieId })
    assert.lengthOf(rows, 1)
    assert.equal(rows[0].id, first.id)
    const refreshed = await client.get('/notifications').header('Authorization', viewer.authorization)
    const item = refreshed.body().data.find((notification: { id: number }) => notification.id === first.id)
    assert.deepInclude(item, { read: true, title: 'Updated release fixture' })
  } finally {
    if (movieId !== undefined) await db.from('notifications').where({ kind: 'release', source_id: movieId }).delete()
    await db.from('movies').where('tmdb_id', tmdbId).delete()
    await db.from('users').where('id', viewer.id).delete()
  }
})
