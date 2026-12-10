import { randomUUID } from 'node:crypto'
import db from '@adonisjs/lucid/services/db'
import { replaceSeats } from '../../app/services/cinema.js'
import { generateShowtimes } from '../../app/services/simulated_programme.js'

/**
 * Setup hook for tests that run a whole catalog sync, which unlists every film it
 * was not given and frees their showtimes. The returned teardown puts the listings
 * and the simulated programme back, so a development catalog survives `npm test`.
 */
export async function preserveCatalog() {
  const listed = await db.from('movies').whereNotNull('listing').select('id', 'listing')
  const programme = await db.from('showtimes').where('seed_key', 'like', 'sim:%').select('id').first()
  return async () => {
    for (const listing of ['now_playing', 'upcoming']) {
      const ids = listed.filter((film) => film.listing === listing).map((film) => film.id)
      if (ids.length > 0) await db.from('movies').whereIn('id', ids).update({ listing })
    }
    if (programme) await generateShowtimes(7)
  }
}

/** A cinema with one room, so a test never relies on the seeded venues. */
export async function createVenue(timeZone = 'America/Monterrey') {
  const [cinemaId] = await db.table('cinemas').insert({
    name: `Test venue ${randomUUID()}`, city: 'Monterrey', time_zone: timeZone,
  })
  const roomId: number = await db.transaction(async (trx) => {
    const [id] = await trx.table('rooms').insert({ cinema_id: cinemaId, name: 'Main', row_count: 1, seats_per_row: 2 })
    await replaceSeats(trx, id, 1, 2)
    return id
  })
  return {
    roomId,
    async remove() {
      const showtimes = (await db.from('showtimes').where('room_id', roomId).select('id')).map((row) => row.id)
      if (showtimes.length > 0) {
        await db.from('reservations').whereIn('showtime_id', showtimes).delete()
        await db.from('showtimes').whereIn('id', showtimes).delete()
      }
      await db.from('rooms').where('id', roomId).delete()
      await db.from('cinemas').where('id', cinemaId).delete()
    },
  }
}
