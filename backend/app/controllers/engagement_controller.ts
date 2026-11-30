import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import { ApiError, isDuplicate } from '../exceptions/api_error.js'
import { catalogToday, genresForMovies, serializeMovie, type MovieRow } from '../services/catalog.js'
import { favoriteValidator, listFavoritesValidator, pageValidator, reviewValidator } from '../validators/engagement.js'

type FavoriteRow = MovieRow & { favorite_id: number }

async function requireMovie(movieId: number) {
  const movie = await db.from('movies').where('id', movieId).first() as MovieRow | undefined
  if (!movie) throw new ApiError(404, 'MOVIE_NOT_FOUND', 'That movie was not found.')
  return movie
}

async function serializeFavorites(rows: FavoriteRow[]) {
  const today = catalogToday()
  const genres = await genresForMovies(rows.map(({ id }) => id))
  return rows.map((movie) => ({
    id: movie.favorite_id,
    movie: serializeMovie(movie, genres.get(movie.id) ?? [], today),
  }))
}

export default class EngagementController {
  async listFavorites({ auth, request, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    const { page = 1, perPage = 20, movieId } = await listFavoritesValidator.validate(request.qs())
    const query = db.from('favorites as f').join('movies as m', 'm.id', 'f.movie_id')
      .where('f.user_id', user.id).select('m.*', 'f.id as favorite_id').orderBy('f.id', 'desc')
    if (movieId !== undefined) query.where('f.movie_id', movieId)
    const result = await query.paginate(page, perPage)
    return {
      data: await serializeFavorites(result.all() as FavoriteRow[]),
      meta: { page, perPage, total: Number(result.total) },
    }
  }

  async addFavorite({ auth, request, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    const { movieId } = await favoriteValidator.validate(request.body())
    const movie = await requireMovie(movieId)
    const { favoriteId, created } = await db.transaction(async (trx) => {
      const key = { user_id: user.id, movie_id: movieId }
      try {
        const [favoriteId] = await trx.table('favorites').insert(key)
        return { favoriteId, created: true }
      } catch (error) {
        if (!isDuplicate(error)) throw error
        const existing = await trx.from('favorites').where(key).select('id').firstOrFail()
        return { favoriteId: existing.id as number, created: false }
      }
    })
    const [favorite] = await serializeFavorites([{ ...movie, favorite_id: favoriteId }])
    return response.status(created ? 201 : 200).send({ data: favorite })
  }

  async removeFavorite({ auth, params, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    const deleted = await db.from('favorites').where({ id: Number(params.id), user_id: user.id }).delete()
    if (!deleted) throw new ApiError(404, 'FAVORITE_NOT_FOUND', 'That favorite was not found.')
    return response.noContent()
  }

  async listReviews({ params, request }: HttpContext) {
    const movieId = Number(params.id)
    const { page = 1, perPage = 20 } = await pageValidator.validate(request.qs())
    await requireMovie(movieId)
    const result = await db.from('reviews as r').join('users as u', 'u.id', 'r.user_id')
      .where('r.movie_id', movieId).select('u.display_name as displayName', 'r.rating', 'r.body')
      .orderBy('r.id', 'desc').paginate(page, perPage)
    return { data: result.all(), meta: { page, perPage, total: Number(result.total) } }
  }

  async createReview({ auth, request, response }: HttpContext) {
    const user = await auth.authenticate()
    const { movieId, rating, body } = await reviewValidator.validate(request.body())
    await requireMovie(movieId)
    try {
      await db.table('reviews').insert({ user_id: user.id, movie_id: movieId, rating, body })
    } catch (error) {
      if (!isDuplicate(error)) throw error
      throw new ApiError(409, 'REVIEW_EXISTS', 'You already reviewed this movie.')
    }
    return response.created({ data: { displayName: user.displayName, rating, body } })
  }
}
