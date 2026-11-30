import { BaseSchema } from '@adonisjs/lucid/schema'

export default class extends BaseSchema {
  async up() {
    this.schema.createTable('genres', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.string('name', 80).notNullable().unique()
      table.integer('tmdb_id').unsigned().nullable().unique()
    })
    this.schema.createTable('movies', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.integer('tmdb_id').unsigned().nullable().unique()
      table.string('title', 255).notNullable()
      table.text('synopsis').nullable()
      table.string('classification', 20).nullable()
      table.smallint('runtime_minutes').unsigned().nullable()
      table.date('release_date').nullable().index()
      table.smallint('release_year').unsigned().nullable().index()
      table.string('poster_url', 512).nullable()
      table.string('trailer_url', 512).nullable()
      table.decimal('catalog_rating', 3, 1).nullable()
      table.decimal('popularity', 12, 3).notNullable().defaultTo(0)
      table.timestamp('created_at').notNullable().defaultTo(this.now())
      table.timestamp('updated_at').notNullable().defaultTo(this.now())
    })
    this.schema.createTable('movie_genres', (table) => {
      table.engine('InnoDB')
      table.integer('movie_id').unsigned().notNullable().references('movies.id').onDelete('CASCADE')
      table.integer('genre_id').unsigned().notNullable().references('genres.id').onDelete('CASCADE')
      table.primary(['movie_id', 'genre_id'])
      table.index(['genre_id', 'movie_id'])
    })
    this.schema.createTable('user_preferences', (table) => {
      table.engine('InnoDB')
      table.integer('user_id').unsigned().notNullable().references('users.id').onDelete('CASCADE')
      table.integer('genre_id').unsigned().notNullable().references('genres.id').onDelete('CASCADE')
      table.primary(['user_id', 'genre_id'])
    })
  }

  async down() {
    this.schema.dropTable('user_preferences')
    this.schema.dropTable('movie_genres')
    this.schema.dropTable('movies')
    this.schema.dropTable('genres')
  }
}
