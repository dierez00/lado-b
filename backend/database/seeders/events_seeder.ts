import { BaseSeeder } from '@adonisjs/lucid/seeders'
import db from '@adonisjs/lucid/services/db'
import { catalogToday } from '../../app/services/catalog.js'
import { syncAnnouncement } from '../../app/services/announcements.js'

export default class EventsSeeder extends BaseSeeder {
  async run() {
    const today = catalogToday()
    const program = [
      { key: 'shortwave', type: 'festival', title: 'Shortwave Film Festival', description: 'An evening of short films and inventive sound design.', venue: 'Lumen Cinema', days: 7 },
      { key: 'salt-sky', type: 'premiere', title: 'Under the Salt Sky: Premiere', description: 'A fictional premiere with a conversation about field recording.', venue: 'The Glasshouse', days: 11 },
      { key: 'orbit-marathon', type: 'marathon', title: 'Late Orbit Marathon', description: 'A late-night program about space, distance, and misplaced transmissions.', venue: 'Lumen Cinema', days: 16 },
      { key: 'reel', type: 'special-screening', title: 'The Reel Room', description: 'An archival projection demonstration and a special screening.', venue: 'The Glasshouse', days: 24 },
    ]

    await db.transaction(async (trx) => {
      for (const item of program) {
        let event = await trx.from('events').where('seed_key', item.key).first()
        if (!event) {
          const [id] = await trx.table('events').insert({
            seed_key: item.key,
            title: item.title,
            description: item.description,
            type: item.type,
            starts_at: today.plus({ days: item.days }).set({ hour: 19 }).toUTC().toFormat('yyyy-MM-dd HH:mm:ss'),
            venue: item.venue,
          })
          event = { id, title: item.title }
        }
        await syncAnnouncement(trx, 'event', event.id, event.title)
      }
    })
  }
}
