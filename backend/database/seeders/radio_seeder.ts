import { BaseSeeder } from '@adonisjs/lucid/seeders'
import db from '@adonisjs/lucid/services/db'
import { syncRadioProgram } from '../../app/services/radio_program.js'

export default class RadioSeeder extends BaseSeeder {
  async run() {
    await db.transaction((trx) => syncRadioProgram(trx))
  }
}
