import { BaseCommand, flags } from '@adonisjs/core/ace'
import type { CommandOptions } from '@adonisjs/core/types/ace'
import env from '#start/env'
import { createSampleSource, createTmdbClient, syncCatalog } from '../app/services/catalog_sync.js'
import { SyncInProgressError } from '../app/services/sync_lock.js'

export default class CatalogSync extends BaseCommand {
  static commandName = 'catalog:sync'
  static description = 'Sync now-playing and upcoming films, genres, posters and trailers from TMDB'
  static options: CommandOptions = { startApp: true }

  @flags.number({ description: 'Pages (20 films each) to read from each TMDB list, 1-10', default: 2 })
  declare pages: number

  @flags.boolean({ description: 'Load the bundled SAMPLE data instead of calling TMDB (development only)' })
  declare fixtures: boolean

  async run() {
    const region = (env.get('TMDB_REGION')?.trim() || 'MX').toUpperCase()
    const language = env.get('TMDB_LANGUAGE')?.trim() || 'en-US'
    const token = env.get('TMDB_TOKEN')?.trim()
    if (!Number.isInteger(this.pages) || this.pages < 1 || this.pages > 10) {
      this.logger.error('--pages must be a whole number from 1 to 10.')
      this.exitCode = 1
      return
    }
    if (!/^[A-Z]{2}$/.test(region) || !/^[a-z]{2}-[A-Z]{2}$/.test(language)) {
      this.logger.error('TMDB_REGION must look like MX and TMDB_LANGUAGE like en-US.')
      this.exitCode = 1
      return
    }
    if (!this.fixtures && !token) {
      this.logger.error('Set TMDB_TOKEN, or pass --fixtures to load the bundled SAMPLE data for development.')
      this.exitCode = 1
      return
    }
    if (this.fixtures && env.get('NODE_ENV') === 'production') {
      this.logger.error('--fixtures loads sample data and is not allowed in production.')
      this.exitCode = 1
      return
    }

    const source = this.fixtures
      ? createSampleSource()
      : createTmdbClient({ token: token!, region, language })
    if (this.fixtures) this.logger.warning('Loading SAMPLE data: hand-written fixtures, not live TMDB.')
    try {
      const summary = await syncCatalog(source, {
        pages: this.pages, region, log: { info: (m) => this.logger.info(m), warning: (m) => this.logger.warning(m) },
      })
      const { retired } = summary
      this.logger.success(
        `Catalog sync (${summary.source}, region ${region}): ${summary.nowPlaying} now playing, ` +
        `${summary.upcoming} upcoming, ${summary.imported} films imported, ${summary.failed.length} skipped, ` +
        `${summary.unlisted} no longer listed, ${summary.genres} genres.`)
      if (retired.deleted + retired.retained + retired.eventsRemoved > 0) {
        this.logger.info(
          `Fictional catalog retired: ${retired.deleted} films deleted (${retired.favoritesRemoved} favorites, ` +
          `${retired.reviewsRemoved} reviews removed with them), ${retired.retained} kept hidden because of ` +
          `reservations, ${retired.showtimesRemoved} unbooked showtimes, ${retired.soundtracksRemoved} ` +
          `fictional score notes, ${retired.eventsRemoved} fictional events removed.`)
      }
      // Nothing imported means the run did not do its job; a few skipped films do not.
      if (summary.imported === 0) {
        this.logger.error('No films were imported.')
        this.exitCode = 1
      }
    } catch (error) {
      // The running sync does this run's work, so a cron or deploy must not fail here.
      if (error instanceof SyncInProgressError) {
        this.logger.warning(`${error.message} Skipping this one.`)
        return
      }
      this.logger.error(`Catalog sync failed: ${error instanceof Error ? error.message : 'unknown error'}`)
      this.exitCode = 1
    }
  }
}
