import { BaseSchema } from '@adonisjs/lucid/schema'

/** The 19 genres of TMDB's /genre/movie/list. Their ids are stable and public. */
const TMDB_GENRES: [number, string][] = [
  [28, 'Action'], [12, 'Adventure'], [16, 'Animation'], [35, 'Comedy'], [80, 'Crime'],
  [99, 'Documentary'], [18, 'Drama'], [10751, 'Family'], [14, 'Fantasy'], [36, 'History'],
  [27, 'Horror'], [10402, 'Music'], [9648, 'Mystery'], [10749, 'Romance'],
  [878, 'Science Fiction'], [10770, 'TV Movie'], [53, 'Thriller'], [10752, 'War'], [37, 'Western'],
]

export default class extends BaseSchema {
  async up() {
    this.schema.alterTable('movies', (table) => {
      // Which TMDB list the film was last seen in. NULL: in neither (archive only).
      table.enu('listing', ['now_playing', 'upcoming']).nullable().index()
      table.dateTime('synced_at').nullable()
      // Set instead of deleting when a retired film still has booked showtimes.
      table.dateTime('retired_at').nullable()
    })
    this.schema.alterTable('radio_segments', (table) => {
      // The transcript names {film}, resolved at read time from the station genre.
      table.boolean('feature_by_genre').notNullable().defaultTo(false)
    })

    this.defer(async (db) => {
      for (const [tmdbId, name] of TMDB_GENRES) {
        // MySQL compares names case-insensitively, so "Science fiction" (the old
        // local row) matches "Science Fiction" and keeps its id for preferences.
        const byId = await db.from('genres').where('tmdb_id', tmdbId).first()
        if (byId) continue
        const byName = await db.from('genres').where('name', name).first()
        if (byName) {
          await db.from('genres').where('id', byName.id).update({ name, tmdb_id: tmdbId })
        } else {
          await db.table('genres').insert({ name, tmdb_id: tmdbId })
        }
      }
    })
  }

  async down() {
    this.schema.alterTable('radio_segments', (table) => table.dropColumn('feature_by_genre'))
    this.schema.alterTable('movies', (table) => {
      table.dropColumn('listing')
      table.dropColumn('synced_at')
      table.dropColumn('retired_at')
    })
  }
}
