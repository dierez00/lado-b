import type { HttpContext } from '@adonisjs/core/http'
import db from '@adonisjs/lucid/services/db'
import type { QueryClientContract } from '@adonisjs/lucid/types/database'
import User from '#models/user'
import { loginValidator, profileValidator, registerValidator } from '../validators/accounts.js'
import { ApiError, isDuplicate } from '../exceptions/api_error.js'

async function profile(user: User, query: QueryClientContract = db.connection()) {
  const preferences = await query.from('user_preferences')
    .where('user_id', user.id).orderBy('genre_id').select('genre_id')
  return {
    id: user.id,
    email: user.email,
    displayName: user.displayName,
    role: user.role,
    preferredGenreIds: preferences.map((row) => Number(row.genre_id)),
  }
}

async function issueSession(user: User) {
  const account = await profile(user)
  const token = await User.accessTokens.create(user)
  return { account, token: token.value!.release() }
}

export default class AccountsController {
  async register({ request, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const { email, displayName, password } = await registerValidator.validate(request.body())
    let user: User
    try {
      user = await User.create({ email, displayName, role: 'member', passwordHash: password })
    } catch (error) {
      if (!isDuplicate(error)) throw error
      throw new ApiError(409, 'EMAIL_IN_USE', 'An account already uses this email.')
    }
    return response.created({ data: await issueSession(user) })
  }

  async login({ request, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const { email, password } = await loginValidator.validate(request.body())
    let user: User
    try {
      user = await User.verifyCredentials(email, password)
    } catch (error) {
      if (typeof error === 'object' && error !== null && 'code' in error &&
          error.code === 'E_INVALID_CREDENTIALS') {
        throw new ApiError(401, 'INVALID_CREDENTIALS', 'Email or password is incorrect.')
      }
      throw error
    }
    return { data: await issueSession(user) }
  }

  async logout({ auth, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    await User.accessTokens.delete(user, user.currentAccessToken.identifier)
    return response.noContent()
  }

  async show({ auth, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    return { data: await profile(await auth.authenticate()) }
  }

  async update({ auth, request, response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    const user = await auth.authenticate()
    const { displayName, preferredGenreIds } = await profileValidator.validate(request.body())
    return db.transaction(async (trx) => {
      await trx.from('users').where('id', user.id).select('id').forUpdate().firstOrFail()
      if (displayName !== undefined) {
        await trx.knexQuery().table('users').where('id', user.id).update({
          display_name: displayName,
          updated_at: trx.knexClient.fn.now(),
        })
        user.displayName = displayName
      }
      if (preferredGenreIds !== undefined) {
        const unique = [...new Set(preferredGenreIds)]
        if (unique.length > 0) {
          const found = await trx.from('genres').whereIn('id', unique).select('id')
          if (found.length !== unique.length) {
            throw new ApiError(422, 'INVALID_PREFERENCES', 'Choose genres from the catalog.')
          }
        }
        await trx.from('user_preferences').where('user_id', user.id).delete()
        if (unique.length > 0) {
          await trx.table('user_preferences').multiInsert(unique.map((genreId) => ({
            user_id: user.id, genre_id: genreId,
          })))
        }
      }
      return { data: await profile(user, trx) }
    })
  }
}
