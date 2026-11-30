import { BaseSeeder } from '@adonisjs/lucid/seeders'
import { refreshSimulatedEvents } from '../../app/services/simulated_programme.js'

export default class EventsSeeder extends BaseSeeder {
  async run() {
    await refreshSimulatedEvents()
  }
}
