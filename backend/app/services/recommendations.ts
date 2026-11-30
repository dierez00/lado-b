import db from '@adonisjs/lucid/services/db'
import { ApiError } from '../exceptions/api_error.js'
import { catalogToday, genresForMovies, serializeMovie, type MovieRow } from './catalog.js'

type SignalKind = 'preference' | 'favorite' | 'review'
type Signal = { genre_id: number, genre_name: string, kind: SignalKind, points: number }
type GenreWeight = { total: number, strongest: Signal | null }

const priority: Record<SignalKind, number> = { preference: 0, favorite: 1, review: 2 }

function compareSignals(a: Signal, b: Signal) {
  return b.points - a.points || priority[a.kind] - priority[b.kind] || a.genre_id - b.genre_id
}

function describe(signal: Signal) {
  const { kind, genre_id: id, genre_name: name } = signal
  const text = kind === 'preference' ? `You prefer ${name} films.`
    : kind === 'favorite' ? `You saved a ${name} film.` : `You rated a ${name} film highly.`
  return { kind, genre: { id, name }, text }
}

export async function recommendationsFor(userId: number, stationId?: number) {
  return db.transaction(async (trx) => {
    const station = stationId === undefined ? null : await trx.from('radio_stations')
      .where('id', stationId).select('genre_id').first()
    if (stationId !== undefined && !station) {
      throw new ApiError(404, 'RADIO_STATION_NOT_FOUND', 'That station was not found.')
    }

    const [rows] = await trx.rawQuery(`
      SELECT g.id AS genre_id, g.name AS genre_name, 'preference' AS kind, 3 AS points
        FROM user_preferences p JOIN genres g ON g.id = p.genre_id WHERE p.user_id = ?
      UNION ALL
      SELECT g.id, g.name, 'favorite', 2
        FROM favorites f JOIN movie_genres mg ON mg.movie_id = f.movie_id
        JOIN genres g ON g.id = mg.genre_id WHERE f.user_id = ?
      UNION ALL
      SELECT g.id, g.name, 'review', CAST(r.rating AS SIGNED) - 3
        FROM reviews r JOIN movie_genres mg ON mg.movie_id = r.movie_id
        JOIN genres g ON g.id = mg.genre_id WHERE r.user_id = ?
    `, [userId, userId, userId])
    const weights = new Map<number, GenreWeight>()
    for (const signal of rows as Signal[]) {
      const weight = weights.get(signal.genre_id) ?? { total: 0, strongest: null }
      weight.total += Number(signal.points)
      if (signal.points > 0 && (!weight.strongest || compareSignals(signal, weight.strongest) < 0)) {
        weight.strongest = signal
      }
      weights.set(signal.genre_id, weight)
    }

    const movies = trx.from('movies as m').select('m.*').whereNull('m.retired_at')
      .whereNotExists(trx.from('favorites as f').select('f.id')
        .whereColumn('f.movie_id', 'm.id').where('f.user_id', userId))
      .whereNotExists(trx.from('reviews as r').select('r.id')
        .whereColumn('r.movie_id', 'm.id').where('r.user_id', userId))
    if (station) {
      movies.whereExists(trx.from('movie_genres as theme').select('theme.movie_id')
        .whereColumn('theme.movie_id', 'm.id').where('theme.genre_id', station.genre_id))
    }

    if (weights.size) {
      const cases = Array.from(weights, ([genre, weight]) => [genre, weight.total])
      const score = trx.raw(`SUM(CASE mg.genre_id ${cases.map(() => 'WHEN ? THEN ?').join(' ')} ELSE 0 END) AS score`, cases.flat())
      const ranked = trx.from('movie_genres as mg').select('mg.movie_id', score)
        .whereIn('mg.genre_id', Array.from(weights.keys())).groupBy('mg.movie_id').havingRaw('score > 0')
      movies.with('ranked', ranked).join('ranked', 'ranked.movie_id', 'm.id')
        .select('ranked.score').orderBy('ranked.score', 'desc')
    }
    movies.orderBy('m.popularity', 'desc').orderBy('m.id').limit(20)
    const matches = await movies as (MovieRow & { score?: string | number })[]
    const movieGenres = await genresForMovies(matches.map((movie) => movie.id), trx)
    const today = catalogToday()
    return {
      mode: weights.size ? 'personalized' : 'popular',
      stationId: stationId ?? null,
      items: matches.map((row) => {
        const genres = movieGenres.get(row.id) ?? []
        const strongest = genres
          .map((genre) => {
            const weight = weights.get(genre.id)
            return weight && weight.total > 0 ? weight.strongest : null
          })
          .filter((signal): signal is Signal => signal != null)
          .sort(compareSignals)[0]
        return {
          movie: serializeMovie(row, genres, today),
          score: row.score === undefined ? null : Number(row.score),
          reason: strongest ? describe(strongest) : null,
        }
      }),
    }
  })
}
