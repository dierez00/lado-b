import { BaseSeeder } from '@adonisjs/lucid/seeders'
import db from '@adonisjs/lucid/services/db'
import { replaceSeats } from '../../app/services/cinema.js'
import { generateShowtimes } from '../../app/services/simulated_programme.js'

export default class ScreeningsSeeder extends BaseSeeder {
  async run() {
    const venueFixtures = [
      { name: 'Lumen Cinema', city: 'Monterrey', zone: 'America/Monterrey', room: 'Auditorium 1', rows: 6, columns: 8 },
      { name: 'The Glasshouse', city: 'Tijuana', zone: 'America/Tijuana', room: 'Studio', rows: 4, columns: 6 },
    ]
    await db.transaction(async (trx) => {
      for (const fixture of venueFixtures) {
        let venue = await trx.from('cinemas').where('name', fixture.name).first()
        if (!venue) {
          const [id] = await trx.table('cinemas').insert({ name: fixture.name, city: fixture.city, time_zone: fixture.zone })
          venue = { id, time_zone: fixture.zone }
        }
        const room = await trx.from('rooms').where({ cinema_id: venue.id, name: fixture.room }).first()
        if (!room) {
          const [id] = await trx.table('rooms').insert({
            cinema_id: venue.id, name: fixture.room, row_count: fixture.rows, seats_per_row: fixture.columns,
          })
          await replaceSeats(trx, id, fixture.rows, fixture.columns)
        }
      }
    })
    // Simulated screenings of whichever films are now playing (none until a catalog sync).
    await generateShowtimes(7)
  }
}
