import { BaseSeeder } from '@adonisjs/lucid/seeders'
import db from '@adonisjs/lucid/services/db'
import programs from '../../resources/radio_program.json' with { type: 'json' }

export default class RadioSeeder extends BaseSeeder {
  async run() {
    await db.transaction(async (trx) => {
      for (const fixture of programs) {
        const genre = await trx.from('genres').where('name', fixture.genre).select('id').firstOrFail()
        await trx.knexQuery().table('radio_stations').insert({
          slug: fixture.slug, name: fixture.name, frequency: fixture.frequency,
          tagline: fixture.tagline, genre_id: genre.id,
        }).onConflict('slug').merge(['name', 'frequency', 'tagline', 'genre_id'])
        const station = await trx.from('radio_stations').where('slug', fixture.slug).select('id').firstOrFail()

        for (const [index, segment] of fixture.segments.entries()) {
          const movie = await trx.from('movies').where('title', segment.movie).whereNull('tmdb_id')
            .orderBy('id').select('id').firstOrFail()
          await trx.knexQuery().table('soundtracks').insert(segment.soundtrack)
            .onConflict('slug').merge(['title', 'credit'])
          const soundtrack = await trx.from('soundtracks').where('slug', segment.soundtrack.slug).select('id').firstOrFail()
          await trx.knexQuery().table('movie_soundtracks').insert({
            movie_id: movie.id, soundtrack_id: soundtrack.id,
          }).onConflict(['movie_id', 'soundtrack_id']).ignore()
          await trx.knexQuery().table('radio_segments').insert({
            station_id: station.id, position: index + 1, title: segment.title, transcript: segment.transcript,
            asset_key: segment.assetKey, movie_id: movie.id, soundtrack_id: soundtrack.id,
          }).onConflict(['station_id', 'position'])
            .merge(['title', 'transcript', 'asset_key', 'movie_id', 'soundtrack_id'])
        }
      }
    })
  }
}
