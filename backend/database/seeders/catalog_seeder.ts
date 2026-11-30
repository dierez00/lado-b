import { BaseSeeder } from '@adonisjs/lucid/seeders'
import { retireFictionalCatalog } from '../../app/services/fictional_catalog.js'

/**
 * Real films come from `node ace catalog:sync` (TMDB, or --fixtures sample data in
 * development). This seeder only makes sure the fictional placeholder films of the
 * first release are gone; it is idempotent and creates no films.
 */
export default class CatalogSeeder extends BaseSeeder {
  async run() {
    await retireFictionalCatalog()
  }
}
