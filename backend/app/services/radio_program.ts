import db from '@adonisjs/lucid/services/db'
import type { TransactionClientContract } from '@adonisjs/lucid/types/database'
import programs from '../../resources/radio_program.json' with { type: 'json' }

/**
 * Idempotently upserts the stations, their HTTPS streams and their segments. Segments
 * carry no film: `{film}` in a transcript is resolved from the station genre when the
 * program is read (see `featuredFilms`).
 */
export async function syncRadioProgram(trx: TransactionClientContract) {
  for (const fixture of programs) {
    const genre = await trx.from('genres').where('name', fixture.genre).select('id').firstOrFail()
    await trx.knexQuery().table('radio_stations').insert({
      slug: fixture.slug, name: fixture.name, frequency: fixture.frequency,
      tagline: fixture.tagline, genre_id: genre.id,
    }).onConflict('slug').merge(['name', 'frequency', 'tagline', 'genre_id'])
    const station = await trx.from('radio_stations').where('slug', fixture.slug).select('id').firstOrFail()

    for (const [index, stream] of fixture.streams.entries()) {
      for (const url of [stream.streamUrl, stream.homepageUrl]) {
        if (!url.startsWith('https://')) throw new Error(`Radio stream URLs must use HTTPS: ${url}`)
      }
      await trx.knexQuery().table('radio_streams').insert({
        station_id: station.id, priority: index + 1, provider: stream.provider,
        stream_url: stream.streamUrl, homepage_url: stream.homepageUrl, active: true,
      }).onConflict(['station_id', 'priority']).merge(['provider', 'stream_url', 'homepage_url'])
    }

    for (const [index, segment] of fixture.segments.entries()) {
      await trx.knexQuery().table('radio_segments').insert({
        station_id: station.id, position: index + 1, title: segment.title, transcript: segment.transcript,
        asset_key: segment.assetKey, movie_id: null, soundtrack_id: null,
        feature_by_genre: segment.featureFilm,
      }).onConflict(['station_id', 'position'])
        .merge(['title', 'transcript', 'asset_key', 'movie_id', 'soundtrack_id', 'feature_by_genre'])
    }
  }
}

/** Now-playing films of the station genre, then any released film of it, best first. */
export async function featuredFilms(genreId: number, limit: number) {
  const base = () => db.from('movies as m')
    .join('movie_genres as mg', 'mg.movie_id', 'm.id').where('mg.genre_id', genreId)
    .whereNull('m.retired_at').whereNotNull('m.tmdb_id')
    .orderBy('m.popularity', 'desc').orderBy('m.id').select('m.id', 'm.title').limit(limit)
  const playing = await base().where('m.listing', 'now_playing') as { id: number, title: string }[]
  return playing.length > 0 ? playing : await base() as { id: number, title: string }[]
}
