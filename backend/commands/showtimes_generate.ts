import { BaseCommand, flags } from '@adonisjs/core/ace'
import type { CommandOptions } from '@adonisjs/core/types/ace'
import { generateShowtimes, refreshSimulatedEvents } from '../app/services/simulated_programme.js'

export default class ShowtimesGenerate extends BaseCommand {
  static commandName = 'showtimes:generate'
  static description = 'Generate simulated showtimes for now-playing films and refresh the simulated events'
  static options: CommandOptions = { startApp: true }

  @flags.number({ description: 'Venue-local days to schedule, 1-30', default: 7 })
  declare days: number

  async run() {
    if (!Number.isInteger(this.days) || this.days < 1 || this.days > 30) {
      this.logger.error('--days must be a whole number from 1 to 30.')
      this.exitCode = 1
      return
    }
    try {
      const summary = await generateShowtimes(this.days)
      await refreshSimulatedEvents()
      this.logger.success(
        `Simulated showtimes: ${summary.created} created, ${summary.removed} removed, ` +
        `${summary.films} now-playing films across ${summary.rooms} rooms. Simulated events refreshed.`)
    } catch (error) {
      this.logger.error(`Showtime generation failed: ${error instanceof Error ? error.message : 'unknown error'}`)
      this.exitCode = 1
    }
  }
}
