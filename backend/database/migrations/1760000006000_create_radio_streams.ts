import { BaseSchema } from '@adonisjs/lucid/schema'

export default class extends BaseSchema {
  async up() {
    this.schema.createTable('radio_streams', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.integer('station_id').unsigned().notNullable().references('radio_stations.id').onDelete('CASCADE')
      table.string('provider', 120).notNullable()
      table.string('stream_url', 300).notNullable()
      table.string('homepage_url', 300).notNullable()
      table.integer('priority').unsigned().notNullable()
      table.boolean('active').notNullable().defaultTo(true)
      table.unique(['station_id', 'priority'])
    })
  }

  async down() {
    this.schema.dropTable('radio_streams')
  }
}
