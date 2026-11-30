import db from '@adonisjs/lucid/services/db'
import { DateTime } from 'luxon'
import { syncAnnouncement } from './announcements.js'

/** The five films that the first release seeded as fictional placeholders. */
export const FICTIONAL_TITLES = [
  'Signal at Midnight', 'The Last Projectionist', 'Under the Salt Sky',
  'A Light Between Stations', 'Orbit No. 7',
]
/** Seed keys of the original events, which described those fictional films. */
export const FICTIONAL_EVENT_KEYS = ['shortwave', 'salt-sky', 'orbit-marathon', 'reel']
const FICTIONAL_CREDIT = 'Fictional score credit:%'

export interface RetirementSummary {
  deleted: number
  /** Kept but hidden because customers hold reservations for their showtimes. */
  retained: number
  showtimesRemoved: number
  favoritesRemoved: number
  reviewsRemoved: number
  soundtracksRemoved: number
  eventsRemoved: number
}

/**
 * Removes the fictional placeholder catalog. Idempotent. Reservations are never
 * deleted: a film with a booked showtime stays in the database with `retired_at`
 * set (hidden from lists and recommendations) and only its unbooked showtimes go.
 * Favorites and reviews of a deleted film are removed with it (their FKs cascade).
 */
export async function retireFictionalCatalog(): Promise<RetirementSummary> {
  return db.transaction(async (trx) => {
    const summary: RetirementSummary = {
      deleted: 0, retained: 0, showtimesRemoved: 0, favoritesRemoved: 0, reviewsRemoved: 0,
      soundtracksRemoved: 0, eventsRemoved: 0,
    }
    const films = await trx.from('movies').whereNull('tmdb_id').whereIn('title', FICTIONAL_TITLES).select('id', 'retired_at')
    for (const film of films) {
      summary.showtimesRemoved += Number(await trx.from('showtimes').where('movie_id', film.id)
        .whereNotExists(trx.from('reservations').select(trx.raw('1')).whereColumn('reservations.showtime_id', 'showtimes.id'))
        .delete())
      await trx.from('movie_soundtracks').where('movie_id', film.id).delete()
      await trx.from('radio_segments').where('movie_id', film.id).update({ movie_id: null, soundtrack_id: null })
      await syncAnnouncement(trx, 'release', Number(film.id), null)
      const booked = await trx.from('showtimes').where('movie_id', film.id).first()
      if (booked) {
        if (film.retired_at === null) {
          await trx.from('movies').where('id', film.id).update({ retired_at: DateTime.utc().toFormat('yyyy-MM-dd HH:mm:ss'), listing: null })
        }
        summary.retained++
        continue
      }
      const [favorites] = await trx.from('favorites').where('movie_id', film.id).count('* as total')
      const [reviews] = await trx.from('reviews').where('movie_id', film.id).count('* as total')
      summary.favoritesRemoved += Number(favorites.total)
      summary.reviewsRemoved += Number(reviews.total)
      await trx.from('movies').where('id', film.id).delete()
      summary.deleted++
    }

    const scores = await trx.from('soundtracks').where('credit', 'like', FICTIONAL_CREDIT).select('id')
    if (scores.length > 0) {
      const scoreIds = scores.map((score) => score.id)
      await trx.from('movie_soundtracks').whereIn('soundtrack_id', scoreIds).delete()
      summary.soundtracksRemoved = Number(await trx.from('soundtracks').whereIn('id', scoreIds).delete())
    }

    const events = await trx.from('events').whereIn('seed_key', FICTIONAL_EVENT_KEYS).select('id')
    for (const event of events) await syncAnnouncement(trx, 'event', Number(event.id), null)
    if (events.length > 0) {
      summary.eventsRemoved = Number(await trx.from('events').whereIn('id', events.map((event) => event.id)).delete())
    }
    return summary
  })
}

/** True when at least one visible film came from TMDB. */
export async function hasRealCatalog(): Promise<boolean> {
  const row = await db.from('movies').whereNotNull('tmdb_id').whereNull('retired_at').select('id').first()
  return Boolean(row)
}

/**
 * Retires the fictional films only once real films exist, so a seed that runs
 * before the first successful `catalog:sync` (for example without TMDB_TOKEN)
 * never leaves the catalog empty. Returns null when it skipped.
 */
export async function retireFictionalIfReplaced(
  hasReal: () => Promise<boolean> = hasRealCatalog,
): Promise<RetirementSummary | null> {
  if (!(await hasReal())) return null
  return retireFictionalCatalog()
}
