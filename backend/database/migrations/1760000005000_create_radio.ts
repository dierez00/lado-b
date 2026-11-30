import { BaseSchema } from '@adonisjs/lucid/schema'

export default class extends BaseSchema {
  async up() {
    this.schema.createTable('radio_stations', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.string('slug', 60).notNullable().unique()
      table.string('name', 100).notNullable()
      table.string('frequency', 10).notNullable()
      table.string('tagline', 200).notNullable()
      table.integer('genre_id').unsigned().notNullable().references('genres.id')
    })
    this.schema.createTable('soundtracks', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.string('slug', 80).notNullable().unique()
      table.string('title', 160).notNullable()
      table.string('credit', 200).notNullable()
    })
    this.schema.createTable('movie_soundtracks', (table) => {
      table.engine('InnoDB')
      table.integer('movie_id').unsigned().notNullable().references('movies.id').onDelete('CASCADE')
      table.integer('soundtrack_id').unsigned().notNullable().references('soundtracks.id')
      table.primary(['movie_id', 'soundtrack_id'])
    })
    this.schema.createTable('radio_segments', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.integer('station_id').unsigned().notNullable().references('radio_stations.id').onDelete('CASCADE')
      table.integer('position').unsigned().notNullable()
      table.string('title', 160).notNullable()
      table.text('transcript').notNullable()
      table.string('asset_key', 80).nullable()
      table.integer('movie_id').unsigned().nullable().references('movies.id').onDelete('SET NULL')
      table.integer('soundtrack_id').unsigned().nullable().references('soundtracks.id').onDelete('SET NULL')
      table.unique(['station_id', 'position'])
    })
  }

  async down() {
    for (const table of ['radio_segments', 'movie_soundtracks', 'soundtracks', 'radio_stations']) {
      this.schema.dropTable(table)
    }
  }
}
