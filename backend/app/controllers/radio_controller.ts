import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import { ApiError } from '../exceptions/api_error.js'

interface StationRow {
  id: number
  slug: string
  name: string
  frequency: string
  tagline: string
  genre_id: number
  genre_name: string
}

function stationQuery() {
  return db.from('radio_stations as station').join('genres as genre', 'genre.id', 'station.genre_id')
    .select('station.*', 'genre.name as genre_name')
}

function stationPayload(row: StationRow) {
  return {
    id: row.id, slug: row.slug, name: row.name, frequency: row.frequency, tagline: row.tagline,
    genre: { id: row.genre_id, name: row.genre_name },
  }
}

interface StreamRow {
  station_id: number
  provider: string
  stream_url: string
  homepage_url: string
}

/** Active streams per station, best first. Third-party audio: LADO B only links to it. */
async function streamsByStation(stationIds: number[]) {
  const grouped = new Map<number, { provider: string; streamUrl: string; homepageUrl: string }[]>()
  if (stationIds.length === 0) return grouped
  const rows = await db.from('radio_streams').whereIn('station_id', stationIds).where('active', true)
    .orderBy('station_id').orderBy('priority').select('station_id', 'provider', 'stream_url', 'homepage_url') as StreamRow[]
  for (const row of rows) {
    const list = grouped.get(row.station_id) ?? []
    list.push({ provider: row.provider, streamUrl: row.stream_url, homepageUrl: row.homepage_url })
    grouped.set(row.station_id, list)
  }
  return grouped
}

export default class RadioController {
  async stations() {
    const rows = await stationQuery().orderBy('id') as StationRow[]
    const streams = await streamsByStation(rows.map((row) => row.id))
    return { data: rows.map((row) => ({ ...stationPayload(row), streams: streams.get(row.id) ?? [] })) }
  }

  async program({ params }: HttpContext) {
    const station = await stationQuery().where('station.id', params.id).first() as StationRow | null
    if (!station) throw new ApiError(404, 'RADIO_STATION_NOT_FOUND', 'That station was not found.')
    const rows = await db.from('radio_segments as item')
      .leftJoin('movies as movie', 'movie.id', 'item.movie_id')
      .leftJoin('soundtracks as score', 'score.id', 'item.soundtrack_id')
      .where('item.station_id', station.id).orderBy('item.position')
      .select('item.id', 'item.position', 'item.title', 'item.transcript', 'item.asset_key',
        'item.movie_id', 'movie.title as movie_title', 'item.soundtrack_id',
        'score.title as soundtrack_title', 'score.credit as soundtrack_credit')
    const streams = await streamsByStation([station.id])
    return { data: {
      station: { ...stationPayload(station), streams: streams.get(station.id) ?? [] },
      segments: rows.map((item) => ({
        id: item.id, position: item.position, title: item.title, transcript: item.transcript,
        assetKey: item.asset_key,
        movie: item.movie_id === null ? null : { id: item.movie_id, title: item.movie_title },
        soundtrack: item.soundtrack_id === null ? null : {
          id: item.soundtrack_id, title: item.soundtrack_title, credit: item.soundtrack_credit,
        },
      })),
    } }
  }

  async soundtracks({ params }: HttpContext) {
    const movie = await db.from('movies').where('id', params.id).select('id').first()
    if (!movie) throw new ApiError(404, 'MOVIE_NOT_FOUND', 'That movie was not found.')
    const rows = await db.from('movie_soundtracks as link')
      .join('soundtracks as score', 'score.id', 'link.soundtrack_id')
      .where('link.movie_id', movie.id).orderBy('score.title').orderBy('score.id')
      .select('score.id', 'score.title', 'score.credit')
    return { data: rows }
  }
}
