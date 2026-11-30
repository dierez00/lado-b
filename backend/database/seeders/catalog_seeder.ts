import { BaseSeeder } from '@adonisjs/lucid/seeders'
import db from '@adonisjs/lucid/services/db'
import { catalogToday } from '../../app/services/catalog.js'
import { syncAnnouncement } from '../../app/services/announcements.js'

export default class CatalogSeeder extends BaseSeeder {
  async run() {
    const today = catalogToday()
    const catalog = [
      { title: 'Signal at Midnight', synopsis: 'An overnight radio operator follows a recurring signal across an empty city.', days: -420, genres: ['Mystery', 'Science fiction'], minutes: 97, rating: 8.1, popularity: 40 },
      { title: 'The Last Projectionist', synopsis: 'A neighborhood cinema faces its final screening when a lost reel turns up.', days: -38, genres: ['Drama'], minutes: 104, rating: 7.6, popularity: 35 },
      { title: 'Under the Salt Sky', synopsis: 'Two siblings cross a salt flat to recover the field recordings their father left behind.', days: -15, genres: ['Adventure', 'Drama'], minutes: 98, rating: 7.1, popularity: 25 },
      { title: 'A Light Between Stations', synopsis: 'A conductor travels the last rail line still playing music after dark.', days: 18, genres: ['Drama', 'Mystery'], minutes: 102, rating: null, popularity: 16 },
      { title: 'Orbit No. 7', synopsis: 'A relay maintenance crew follows an unexplained transmission to a silent station.', days: 33, genres: ['Science fiction', 'Adventure'], minutes: 110, rating: null, popularity: 32 },
    ]

    await db.transaction(async (trx) => {
      for (const film of catalog) {
        const release = today.plus({ days: film.days })
        let local = await trx.from('movies').where('title', film.title).whereNull('tmdb_id').first()
        if (!local) {
          const [id] = await trx.table('movies').insert({
            title: film.title,
            synopsis: film.synopsis,
            release_date: release.toISODate(),
            release_year: release.year,
            classification: 'B',
            runtime_minutes: film.minutes,
            catalog_rating: film.rating,
            popularity: film.popularity,
          })
          local = { id, release_date: release.toISODate() }
        }
        const isFuture = local.release_date != null && local.release_date > today.toISODate()!
        await syncAnnouncement(trx, 'release', local.id, isFuture ? (local.title ?? film.title) : null)
        for (const name of film.genres) {
          await trx.knexQuery().table('genres').insert({ name }).onConflict('name').ignore()
          const genre = await trx.from('genres').where('name', name).select('id').firstOrFail()
          await trx.knexQuery().table('movie_genres').insert({ movie_id: local.id, genre_id: genre.id })
            .onConflict(['movie_id', 'genre_id']).ignore()
        }
      }
    })
  }
}
