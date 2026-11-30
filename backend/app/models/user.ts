import { compose } from '@adonisjs/core/helpers'
import hash from '@adonisjs/core/services/hash'
import { DbAccessTokensProvider } from '@adonisjs/auth/access_tokens'
import { withAuthFinder } from '@adonisjs/auth/mixins/lucid'
import { BaseModel, column } from '@adonisjs/lucid/orm'
import type { DateTime } from 'luxon'

export default class User extends compose(
  BaseModel,
  withAuthFinder(() => hash.use('scrypt'), { uids: ['email'], passwordColumnName: 'passwordHash' }),
) {
  @column({ isPrimary: true }) declare id: number
  @column() declare email: string
  @column() declare displayName: string
  @column({ serializeAs: null }) declare passwordHash: string
  @column() declare role: 'member' | 'admin'
  @column.dateTime({ autoCreate: true }) declare createdAt: DateTime
  @column.dateTime({ autoCreate: true, autoUpdate: true }) declare updatedAt: DateTime

  static accessTokens = DbAccessTokensProvider.forModel(User, { expiresIn: '7 days' })
}
