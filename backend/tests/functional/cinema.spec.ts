import { randomUUID } from 'node:crypto'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import type { ApiRequest } from '@japa/api-client'
import { DateTime } from 'luxon'
import User from '#models/user'
import { replaceSeats, utcSql, venueDateTime } from '../../app/services/cinema.js'
import { catalogToday } from '../../app/services/catalog.js'
import { importTmdbMovie } from '../../app/services/tmdb.js'

async function account(role: 'member' | 'admin' = 'member') {
  const user = await User.create({
    email: `booking-${randomUUID()}@example.invalid`,
    displayName: 'Booking test account',
    passwordHash: 'valid password for a disposable integration test',
    role,
  })
  const token = await User.accessTokens.create(user)
  return { id: user.id, bearer: `Bearer ${token.value!.release()}` }
}

async function fixture() {
  const zone = 'America/Tijuana'
  const starts = DateTime.now().setZone(zone).plus({ days: 4 }).startOf('day').set({ hour: 23, minute: 20 })
  const [cinemaId] = await db.table('cinemas').insert({
    name: `Test Cinema ${randomUUID()}`, city: 'Tijuana', time_zone: zone,
  })
  return db.transaction(async (trx) => {
    const [roomId] = await trx.table('rooms').insert({ cinema_id: cinemaId, name: 'Main', row_count: 2, seats_per_row: 3 })
    const [otherRoom] = await trx.table('rooms').insert({ cinema_id: cinemaId, name: 'Studio', row_count: 1, seats_per_row: 3 })
    await replaceSeats(trx, roomId, 2, 3)
    await replaceSeats(trx, otherRoom, 1, 3)
    const [movieId] = await trx.table('movies').insert({
      title: `Cinema movie ${randomUUID()}`, release_date: catalogToday().minus({ days: 1 }).toISODate(),
    })
    const [showtimeId] = await trx.table('showtimes').insert({
      movie_id: movieId, room_id: roomId, starts_at: utcSql(starts), published: true,
    })
    const [draft] = await trx.table('showtimes').insert({
      movie_id: movieId, room_id: roomId, starts_at: utcSql(starts.plus({ days: 1 })), published: false,
    })
    const [past] = await trx.table('showtimes').insert({
      movie_id: movieId, room_id: roomId, starts_at: utcSql(DateTime.utc().minus({ days: 1 })), published: true,
    })
    const seats = await trx.from('seats').where('room_id', roomId).orderBy('id').select('id')
    const foreignSeat = (await trx.from('seats').where('room_id', otherRoom).select('id').firstOrFail()).id
    return {
      cinemaId, roomId, otherRoom, movieId, showtimeId, draft, past, starts,
      seatIds: seats.map((seat) => seat.id) as number[], foreignSeat: Number(foreignSeat),
    }
  })
}

async function cleanup(data: Awaited<ReturnType<typeof fixture>>, users: number[] = []) {
  const showtimes = [data.showtimeId, data.draft, data.past]
  await db.from('reservations').whereIn('showtime_id', showtimes).delete()
  await db.from('showtimes').whereIn('id', showtimes).delete()
  await db.from('rooms').whereIn('id', [data.roomId, data.otherRoom]).delete()
  await db.from('cinemas').where('id', data.cinemaId).delete()
  await db.from('movies').where('id', data.movieId).delete()
  if (users.length) await db.from('users').whereIn('id', users).delete()
}

test('public cinema reads use the venue calendar and expose only the future published screen schedule', async ({ client, assert }) => {
  const data = await fixture()
  try {
    const venues = await client.get('/cinemas')
    venues.assertStatus(200)
    const venue = venues.body().data.find((item: { id: number }) => item.id === data.cinemaId)
    assert.equal(venue.timeZone, 'America/Tijuana')
    assert.include(venue.rooms.map((room: { id: number }) => room.id), data.roomId)

    const search = { movieId: data.movieId, cinemaId: data.cinemaId, date: data.starts.toISODate()! }
    const local = await client.get('/showtimes').qs(search)
    local.assertStatus(200)
    assert.deepInclude(local.body().data[0], {
      id: data.showtimeId, localDate: data.starts.toISODate(), localTime: '23:20', startsAt: data.starts.toUTC().toISO(),
    })
    assert.notEqual(data.starts.toISODate(), data.starts.toUTC().toISODate())
    assert.lengthOf(local.body().data, 1)
    const wrongDay = await client.get('/showtimes').qs({ ...search, date: data.starts.toUTC().toISODate()! })
    assert.isEmpty(wrongDay.body().data)
    const invalid = await client.get('/showtimes').qs({ date: '2030-02-30' })
    invalid.assertStatus(422)
    const live = await client.get('/movies').qs({ q: 'Cinema movie', perPage: 50 })
    assert.include(live.body().data.map((item: { id: number }) => item.id), data.movieId)
    ;(await client.get(`/showtimes/${data.draft}/seats`)).assertStatus(404)
    ;(await client.get(`/showtimes/${data.past}/seats`)).assertStatus(404)
    const seats = await client.get(`/showtimes/${data.showtimeId}/seats`)
    seats.assertStatus(200)
    assert.deepEqual(seats.body().data.seats[0], {
      id: data.seatIds[0], row: 'A', number: 1, label: 'A1', available: true,
    })
  } finally {
    await cleanup(data)
  }
})

test('competing sessions confirm one seat only and a mixed reservation leaves no orphan', async ({ client, assert }) => {
  const data = await fixture()
  const first = await account()
  const second = await account()
  const [seat, free, next] = data.seatIds
  const reserve = (who: { bearer: string }, seatIds: number[], showtimeId = data.showtimeId) =>
    client.post('/reservations').header('Authorization', who.bearer).json({
      showtimeId, seatIds, userId: who === first ? second.id : first.id,
    })
  try {
    ;(await client.post('/reservations').json({ showtimeId: data.showtimeId, seatIds: [seat] })).assertStatus(401)
    ;(await reserve(first, [])).assertStatus(422)
    ;(await reserve(first, [seat, seat])).assertStatus(422)
    ;(await reserve(first, [data.foreignSeat])).assertStatus(422)
    ;(await reserve(first, [seat], data.past)).assertStatus(422)
    ;(await reserve(first, [seat], data.draft)).assertStatus(404)

    const results = await Promise.all([reserve(first, [seat]), reserve(second, [seat])])
    const firstWon = results[0].status() === 201
    const [winner, loser] = firstWon ? [first, second] : [second, first]
    const [accepted, rejected] = firstWon ? results : [results[1], results[0]]
    accepted.assertStatus(201)
    rejected.assertStatus(409)
    assert.equal(rejected.body().error.code, 'SEATS_UNAVAILABLE')
    assert.deepInclude(accepted.body().data, { simulated: true })
    assert.deepEqual(accepted.body().data.seats, [{ id: seat, label: 'A1' }])

    const mixed = await reserve(loser, [free, seat])
    mixed.assertStatus(409)
    assert.equal(mixed.body().error.code, 'SEATS_UNAVAILABLE')
    const records = await db.from('reservations').where('showtime_id', data.showtimeId)
    assert.deepEqual(records.map((record) => record.user_id), [winner.id])
    const links = await db.from('reservation_seats').where('showtime_id', data.showtimeId)
    assert.deepEqual(links.map((record) => record.seat_id), [seat])

    const seats = (await client.get(`/showtimes/${data.showtimeId}/seats`)).body().data.seats
    assert.isFalse(seats.find((entry: { id: number }) => entry.id === seat).available)
    assert.isTrue(seats.find((entry: { id: number }) => entry.id === free).available)
    const history = await client.get('/reservations/me').header('Authorization', winner.bearer).qs({ showtimeId: data.showtimeId })
    assert.deepEqual(history.body().data.map((entry: { id: number }) => entry.id), [accepted.body().data.id])
    const other = await client.get('/reservations/me').header('Authorization', loser.bearer).qs({ showtimeId: data.showtimeId, userId: winner.id })
    assert.deepEqual(other.body().data, [])

    for (const change of [{ showtime_id: data.draft, seat_id: next }, { showtime_id: data.showtimeId, seat_id: data.foreignSeat }]) {
      await assert.rejects(() => db.table('reservation_seats').insert({
        reservation_id: accepted.body().data.id, room_id: data.roomId, ...change,
      }), /foreign key constraint fails/i)
    }
    ;(await reserve(loser, [free])).assertStatus(201)
  } finally {
    await cleanup(data, [first.id, second.id])
  }
})

test('admin manages movies, events, rooms and showtimes while preserving booked screenings', async ({ client, assert }) => {
  const data = await fixture()
  const admin = await account('admin')
  const member = await account()
  const resources: [string, number][] = []
  const headers = <B, R, Q>(request: ApiRequest<B, R, Q>) => request.header('Authorization', admin.bearer)
  try {
    ;(await client.get('/admin/summary')).assertStatus(401)
    ;(await client.get('/admin/summary').header('Authorization', member.bearer)).assertStatus(403)
    const date = catalogToday().plus({ days: 2 }).toISODate()!
    const movie = { title: `Admin movie ${randomUUID()}`, releaseDate: date, synopsis: 'A local feature.' }
    ;(await client.post('/admin/movies').header('Authorization', member.bearer).json(movie)).assertStatus(403)
    const summary = await headers(client.get('/admin/summary'))
    summary.assertStatus(200)
    assert.deepEqual(Object.keys(summary.body().data).sort(), ['events', 'movies', 'reservations', 'rooms', 'showtimes'])

    const createdMovie = await headers(client.post('/admin/movies')).json(movie)
    createdMovie.assertStatus(201)
    const movieId = createdMovie.body().data.id as number
    resources.push(['movies', movieId])
    const release = await db.from('notifications').where({ kind: 'release', source_id: movieId }).firstOrFail()
    const editedMovie = await headers(client.patch(`/admin/movies/${movieId}`)).json({ ...movie, title: 'Updated feature' })
    editedMovie.assertStatus(200)
    assert.equal((await db.from('notifications').where('id', release.id).firstOrFail()).title, 'Updated feature')

    const event = { title: `Launch ${randomUUID()}`, venue: 'Studio', description: 'A festival.', type: 'festival', startsAt: data.starts.toISO()! }
    const createdEvent = await headers(client.post('/admin/events')).json(event)
    createdEvent.assertStatus(201)
    const eventId = createdEvent.body().data.id as number
    resources.push(['events', eventId])
    const announcement = await db.from('notifications').where({ kind: 'event', source_id: eventId }).firstOrFail()
    ;(await headers(client.patch(`/admin/events/${eventId}`)).json({ ...event, title: 'Updated festival' })).assertStatus(200)
    assert.equal((await db.from('notifications').where('id', announcement.id).firstOrFail()).title, 'Updated festival')

    const room = { cinemaId: data.cinemaId, name: 'Room to manage', rowCount: 2, seatsPerRow: 6 }
    const createdRoom = await headers(client.post('/admin/rooms')).json(room)
    createdRoom.assertStatus(201)
    const roomId = createdRoom.body().data.id as number
    resources.push(['rooms', roomId])
    ;(await headers(client.patch(`/admin/rooms/${roomId}`)).json({ ...room, seatsPerRow: 5 })).assertStatus(200)
    assert.lengthOf(await db.from('seats').where('room_id', roomId), 10)

    const showtime = { movieId, roomId, startsAt: data.starts.toUTC().toISO()!, published: false }
    const createdShowtime = await headers(client.post('/admin/showtimes')).json(showtime)
    createdShowtime.assertStatus(201)
    const showtimeId = createdShowtime.body().data.id as number
    resources.push(['showtimes', showtimeId])
    ;(await headers(client.patch(`/admin/showtimes/${showtimeId}`)).json({ ...showtime, published: true })).assertStatus(200)
    for (const [table, id] of resources) {
      const listed = await headers(client.get(`/admin/${table}`).qs({ perPage: 50 }))
      listed.assertStatus(200)
      assert.include(listed.body().data.map((row: { id: number }) => row.id), id)
      ;(await client.delete(`/admin/${table}/${id}`).header('Authorization', member.bearer)).assertStatus(403)
    }

    ;(await client.post('/reservations').header('Authorization', member.bearer)
      .json({ showtimeId: data.showtimeId, seatIds: [data.seatIds[0]] })).assertStatus(201)
    ;(await headers(client.delete(`/admin/showtimes/${data.showtimeId}`))).assertStatus(409)
    ;(await headers(client.patch(`/admin/showtimes/${data.showtimeId}`)).json({
      movieId: data.movieId, roomId: data.roomId, startsAt: data.starts.plus({ hours: 1 }).toISO(), published: true,
    })).assertStatus(409)
    ;(await headers(client.delete(`/admin/movies/${data.movieId}`))).assertStatus(409)
    ;(await headers(client.patch(`/admin/rooms/${data.roomId}`)).json({
      cinemaId: data.cinemaId, name: 'Main', rowCount: 2, seatsPerRow: 4,
    })).assertStatus(409)

    for (const [table, id] of resources.slice().reverse()) {
      ;(await headers(client.delete(`/admin/${table}/${id}`))).assertStatus(204)
    }
    assert.isEmpty(await db.from('notifications').where('id', release.id))
    assert.isEmpty(await db.from('notifications').where('id', announcement.id))
  } finally {
    for (const [table, id] of resources.slice().reverse()) {
      if (table === 'movies' || table === 'events') {
        await db.from('notifications').where({ kind: table === 'movies' ? 'release' : 'event', source_id: id }).delete()
      }
      await db.from(table).where('id', id).delete()
    }
    await cleanup(data, [admin.id, member.id])
  }
})


test('wall-clock showtime input resolves in the venue zone and rejects DST gaps and repeats', async ({ assert }) => {
  const tijuana = venueDateTime('2030-06-05T19:30', 'America/Tijuana')
  assert.equal(tijuana.toUTC().toISO(), '2030-06-06T02:30:00.000Z')
  assert.equal(venueDateTime('2030-06-05T19:30:00', 'America/Tijuana').toMillis(), tijuana.toMillis())
  assert.equal(venueDateTime('2030-01-05T19:30', 'America/Tijuana').toUTC().toISO(), '2030-01-06T03:30:00.000Z')
  assert.equal(venueDateTime('2030-06-05T19:30', 'America/Monterrey').toUTC().toISO(), '2030-06-06T01:30:00.000Z')
  assert.equal(venueDateTime('2030-06-05T19:30-06:00', 'America/Tijuana').toUTC().toISO(), '2030-06-06T01:30:00.000Z')
  assert.throws(() => venueDateTime('2030-03-10T02:30', 'America/Tijuana'), /does not exist/)
  assert.throws(() => venueDateTime('2030-11-03T01:30', 'America/Tijuana'), /happens twice/)
  assert.equal(venueDateTime('2030-11-03T02:30', 'America/Tijuana').toUTC().toISO(), '2030-11-03T10:30:00.000Z')
  assert.throws(() => venueDateTime('not a date', 'America/Tijuana'))
})

test('admin schedules a showtime with a local time in the cinema zone', async ({ client, assert }) => {
  const data = await fixture()
  const admin = await account('admin')
  const headers = <B, R, Q>(request: ApiRequest<B, R, Q>) => request.header('Authorization', admin.bearer)
  const created: number[] = []
  try {
    const local = data.starts.plus({ days: 10 }).set({ hour: 20, minute: 45 })
    const base = { movieId: data.movieId, roomId: data.roomId, published: true }
    const response = await headers(client.post('/admin/showtimes'))
      .json({ ...base, startsAt: local.toFormat("yyyy-MM-dd'T'HH:mm") })
    response.assertStatus(201)
    created.push(response.body().data.id)
    assert.equal(response.body().data.timeZone, 'America/Tijuana')
    assert.equal(response.body().data.localTime, '20:45')
    assert.equal(response.body().data.localDate, local.toISODate())
    assert.equal(response.body().data.startsAt, local.toUTC().toISO())

    const gap = await headers(client.post('/admin/showtimes')).json({ ...base, startsAt: '2030-03-10T02:30' })
    gap.assertStatus(422)
    assert.equal(gap.body().error.code, 'NONEXISTENT_LOCAL_TIME')
    const repeat = await headers(client.post('/admin/showtimes')).json({ ...base, startsAt: '2030-11-03T01:30' })
    repeat.assertStatus(422)
    assert.equal(repeat.body().error.code, 'AMBIGUOUS_LOCAL_TIME')
  } finally {
    await db.from('showtimes').whereIn('id', created).delete()
    await cleanup(data, [admin.id])
  }
})

test('TMDB reimport refreshes metadata without moving a scheduled release date or year', async ({ client, assert }) => {
  const data = await fixture()
  const member = await account()
  const tmdbId = 1987654371
  const previous = catalogToday().minus({ years: 2 })
  const released = catalogToday().minus({ years: 1 })
  const revised = catalogToday().plus({ years: 1 })
  const title = `Festival import ${randomUUID()}`
  const film = (date: DateTime, overview: string) => ({
    id: tmdbId, title, overview, release_dates: { results: [
      { iso_3166_1: 'MX', release_dates: [{ type: 3, release_date: date.toISODate() }] },
    ] },
  })
  let movieId: number | undefined
  try {
    movieId = await importTmdbMovie(tmdbId, async () => film(previous, 'Original metadata.'))
    const imported = await importTmdbMovie(tmdbId, async () => film(released, 'Before scheduling.'))
    assert.equal(imported, movieId)
    const before = await client.get(`/movies/${movieId}`)
    assert.deepInclude(before.body().data, { releaseDate: released.toISODate(), releaseYear: released.year })
    await db.from('showtimes').where('id', data.showtimeId).update({ movie_id: movieId })

    assert.equal(await importTmdbMovie(tmdbId, async () => film(revised, 'Refreshed synopsis.')), movieId)
    const detail = await client.get(`/movies/${movieId}`)
    detail.assertStatus(200)
    assert.deepInclude(detail.body().data, {
      synopsis: 'Refreshed synopsis.', releaseDate: released.toISODate(), releaseYear: released.year,
    })
    const nowShowing = await client.get('/movies').qs({ q: title })
    assert.deepEqual(nowShowing.body().data.map((movie: { id: number }) => movie.id), [movieId])
    assert.isEmpty(await db.from('notifications').where({ kind: 'release', source_id: movieId }))
    const booking = await client.post('/reservations').header('Authorization', member.bearer)
      .json({ showtimeId: data.showtimeId, seatIds: [data.seatIds[0]] })
    booking.assertStatus(201)
  } finally {
    await cleanup(data, [member.id])
    if (movieId !== undefined) {
      await db.from('notifications').where({ kind: 'release', source_id: movieId }).delete()
      await db.from('movies').where('id', movieId).delete()
    }
  }
})
