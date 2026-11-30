import db from '@adonisjs/lucid/services/db'
import { DateTime } from 'luxon'
import { syncAnnouncement } from './announcements.js'
import { catalogToday } from './catalog.js'
import { utcSql, venueDateTime } from './cinema.js'

/** Local start times of the simulated screenings in every room. */
export const SLOT_TIMES = ['16:00', '19:00', '22:00']

export interface ShowtimeSummary { created: number, removed: number, films: number, rooms: number }

/**
 * Rolling simulated programme: for the next `days` venue-local days, every room gets
 * a showtime per slot for a now-playing film. Film choice is a deterministic rotation
 * over the popularity-ordered list, keyed by calendar day, so repeated runs are
 * idempotent. Showtimes are identified by seed key `sim:<room>:<date>:<slot>`; an
 * existing one is never moved. Showtimes with reservations are never touched, and
 * only unbooked future simulated showtimes of films that stopped playing are removed.
 */
export async function generateShowtimes(days: number, now = DateTime.utc()): Promise<ShowtimeSummary> {
  return db.transaction(async (trx) => {
    const today = catalogToday().toISODate()!
    const films = await trx.from('movies')
      .where('listing', 'now_playing').whereNull('retired_at')
      .whereNotNull('release_date').where('release_date', '<=', today)
      .orderBy('popularity', 'desc').orderBy('id').select('id')
    const nowPlaying = films.map((film) => Number(film.id))

    // Free the slots of films that left the lists, unless someone booked them.
    const stale = trx.from('showtimes').where('seed_key', 'like', 'sim:%')
      .where('starts_at', '>', utcSql(now))
      .whereNotExists(trx.from('reservations').select(trx.raw('1')).whereColumn('reservations.showtime_id', 'showtimes.id'))
    if (nowPlaying.length > 0) stale.whereNotIn('movie_id', nowPlaying)
    const removed = Number(await stale.delete())

    const rooms = await trx.from('rooms as r').join('cinemas as c', 'c.id', 'r.cinema_id')
      .orderBy('r.id').select('r.id', 'c.time_zone')
    let created = 0
    if (nowPlaying.length > 0) {
      for (const [roomIndex, room] of rooms.entries()) {
        const firstDay = now.setZone(room.time_zone).startOf('day')
        for (let offset = 0; offset < days; offset++) {
          const day = firstDay.plus({ days: offset })
          const daySequence = Math.floor(DateTime.fromISO(day.toISODate()!, { zone: 'utc' }).toMillis() / 86_400_000)
          for (const [slot, time] of SLOT_TIMES.entries()) {
            let startsAt: DateTime
            try {
              startsAt = venueDateTime(`${day.toISODate()}T${time}`, room.time_zone)
            } catch {
              continue // Wall-clock time skipped or repeated by a DST change.
            }
            if (startsAt <= now) continue
            const sequence = (daySequence * rooms.length + roomIndex) * SLOT_TIMES.length + slot
            const movieId = nowPlaying[sequence % nowPlaying.length]!
            const inserted = await trx.knexQuery().table('showtimes').insert({
              seed_key: `sim:${room.id}:${day.toISODate()}:${slot}`, room_id: room.id, movie_id: movieId,
              starts_at: utcSql(startsAt), published: true,
            }).onConflict('seed_key').ignore()
            // Insert-ignore reports an affected row only when it really inserted.
            if (Array.isArray(inserted) ? inserted[0] !== 0 : Boolean(inserted)) created++
          }
        }
      }
    }
    return { created, removed, films: nowPlaying.length, rooms: rooms.length }
  })
}

/**
 * Generic, clearly simulated events. None names a real film or asserts a fact about
 * one. Dates roll forward on every run so the list never goes stale.
 */
export const SIMULATED_EVENTS = [
  { key: 'sim-shorts', type: 'festival', title: 'Short Film Night', days: 7, venue: 'Lumen Cinema',
    description: 'Simulated event for demonstration: an evening of short films and conversation with local filmmakers.' },
  { key: 'sim-opening', type: 'premiere', title: 'Opening Night Mixer', days: 11, venue: 'The Glasshouse',
    description: 'Simulated event for demonstration: a premiere-style evening to meet other film fans.' },
  { key: 'sim-marathon', type: 'marathon', title: 'Late Night Marathon', days: 16, venue: 'Lumen Cinema',
    description: 'Simulated event for demonstration: an all-night marathon program. Titles are announced at the door.' },
  { key: 'sim-special', type: 'special-screening', title: 'Film Club Special Screening', days: 24, venue: 'The Glasshouse',
    description: 'Simulated event for demonstration: a members-only special screening followed by a discussion.' },
]

export async function refreshSimulatedEvents() {
  const today = catalogToday()
  await db.transaction(async (trx) => {
    for (const item of SIMULATED_EVENTS) {
      const values = {
        title: item.title, description: item.description, type: item.type, venue: item.venue,
        starts_at: utcSql(today.plus({ days: item.days }).set({ hour: 19 })),
      }
      await trx.knexQuery().table('events').insert({ seed_key: item.key, ...values })
        .onConflict('seed_key').merge(Object.keys(values))
      const event = await trx.from('events').where('seed_key', item.key).select('id', 'title').firstOrFail()
      await syncAnnouncement(trx, 'event', Number(event.id), event.title)
    }
  })
}
