import { BaseCommand, args } from '@adonisjs/core/ace'
import type { CommandOptions } from '@adonisjs/core/types/ace'
import env from '#start/env'
import { fetchTmdbDetails, importTmdbMovie } from '../app/services/tmdb.js'

export default class TmdbImport extends BaseCommand {
  static commandName = 'tmdb:import'
  static description = 'Import up to 20 specified TMDB movies into the local catalog'
  static options: CommandOptions = { startApp: true }

  @args.spread({ description: 'Individual positive TMDB numeric movie IDs' })
  declare ids: string[]

  async run() {
    const token = env.get('TMDB_TOKEN')?.trim()
    const ids = this.ids.map(Number)
    if (!token || ids.length === 0 || ids.length > 20 ||
      this.ids.some((id) => !/^[1-9]\d*$/.test(id)) ||
      ids.some((id) => !Number.isSafeInteger(id) || id > 4294967295)) {
      this.logger.error('Set TMDB_TOKEN and supply between one and 20 valid TMDB movie IDs.')
      this.exitCode = 1
      return
    }

    for (const id of new Set(ids)) {
      try {
        const localId = await importTmdbMovie(id, (tmdbId) => fetchTmdbDetails(tmdbId, token))
        this.logger.success(`TMDB #${id} imported as local movie #${localId}.`)
      } catch {
        this.logger.error(`Could not import TMDB #${id}; other requested imports are unaffected.`)
        this.exitCode = 1
      }
    }
  }
}
