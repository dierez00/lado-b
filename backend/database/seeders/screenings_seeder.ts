import { BaseSeeder } from '@adonisjs/lucid/seeders'
import db from '@adonisjs/lucid/services/db'
import { DateTime } from 'luxon'
import { replaceSeats, utcSql } from '../../app/services/cinema.js'

export default class ScreeningsSeeder extends BaseSeeder {
  async run() {
    const venueFixtures = [
      { name: 'Lumen Cinema', city: 'Monterrey', zone: 'America/Monterrey', room: 'Auditorium 1', rows: 6, columns: 8 },
      { name: 'The Glasshouse', city: 'Tijuana', zone: 'America/Tijuana', room: 'Studio', rows: 4, columns: 6 },
    ]
    const titles = ['Signal at Midnight', 'The Last Projectionist', 'Under the Salt Sky']
    await db.transaction(async (trx) => {
      for (const [venueIndex, fixture] of venueFixtures.entries()) {
        let venue = await trx.from('cinemas').where('name', fixture.name).first()
        if (!venue) {
          const [id] = await trx.table('cinemas').insert({ name: fixture.name, city: fixture.city, time_zone: fixture.zone })
          venue = { id, time_zone: fixture.zone }
        }
        let room = await trx.from('rooms').where({ cinema_id: venue.id, name: fixture.room }).first()
        if (!room) {
          const [id] = await trx.table('rooms').insert({
            cinema_id: venue.id, name: fixture.room, row_count: fixture.rows, seats_per_row: fixture.columns,
          })
          await replaceSeats(trx, id, fixture.rows, fixture.columns)
          room = { id }
        }
        const day = DateTime.now().setZone(venue.time_zone).startOf('day')
        const now = DateTime.utc()
        for (let offset = 0; offset < 4; offset++) {
          for (const [index, title] of titles.entries()) {
            const startsAt = day.plus({ days: offset }).set({ hour: 16 + index * 3 })
            if (startsAt <= now) continue
            const movie = await trx.from('movies').where('title', title).whereNull('tmdb_id').first()
            if (!movie) continue
            // Preserve booked screenings and repeat seeds without resetting availability.
            const seedKey = `${venueIndex}:${startsAt.toISODate()}:${index}`
            await trx.knexQuery().table('showtimes').insert({
              seed_key: seedKey, room_id: room.id, movie_id: movie.id,
              starts_at: utcSql(startsAt), published: true,
            }).onConflict('seed_key').ignore()
          }
        }
      }
    })
  }
}
