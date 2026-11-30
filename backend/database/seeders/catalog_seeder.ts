import { BaseSeeder } from '@adonisjs/lucid/seeders'
import { retireFictionalIfReplaced } from '../../app/services/fictional_catalog.js'

/**
 * Real films come from `node ace catalog:sync` (TMDB, or --fixtures sample data in
 * development). This seeder retires the fictional placeholder films of the first
 * release only once real films exist, so seeding before the first successful sync
 * never empties the catalog. It is idempotent and creates no films.
 */
export default class CatalogSeeder extends BaseSeeder {
  async run() {
    await retireFictionalIfReplaced()
  }
}
