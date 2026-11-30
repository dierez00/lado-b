import { BaseSchema } from '@adonisjs/lucid/schema'

export default class extends BaseSchema {
  async up() {
    this.schema.createTable('favorites', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.integer('user_id').unsigned().notNullable().references('users.id').onDelete('CASCADE')
      table.integer('movie_id').unsigned().notNullable().references('movies.id').onDelete('CASCADE')
      table.unique(['user_id', 'movie_id'])
    })
    this.schema.createTable('reviews', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.integer('user_id').unsigned().notNullable().references('users.id').onDelete('CASCADE')
      table.integer('movie_id').unsigned().notNullable().references('movies.id').onDelete('CASCADE')
      table.tinyint('rating').unsigned().notNullable()
      table.text('body').notNullable()
      table.unique(['user_id', 'movie_id'])
      table.index(['movie_id', 'id'])
      table.check('rating between 1 and 5')
    })
    this.schema.createTable('events', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.string('seed_key', 80).nullable().unique()
      table.string('title', 160).notNullable()
      table.text('description').notNullable()
      table.enu('type', ['festival', 'premiere', 'marathon', 'special-screening']).notNullable()
      table.dateTime('starts_at').notNullable().index()
      table.string('venue', 160).notNullable()
      table.unique(['type', 'title', 'starts_at', 'venue'], { indexName: 'events_publication_key' })
    })
    this.schema.createTable('notifications', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.enu('kind', ['event', 'release']).notNullable()
      table.integer('source_id').unsigned().notNullable()
      table.string('title', 255).notNullable()
      table.dateTime('created_at').notNullable()
      table.unique(['kind', 'source_id'])
    })
    this.schema.createTable('notification_reads', (table) => {
      table.engine('InnoDB')
      table.integer('user_id').unsigned().notNullable().references('users.id').onDelete('CASCADE')
      table.integer('notification_id').unsigned().notNullable().references('notifications.id').onDelete('CASCADE')
      table.timestamp('read_at').notNullable().defaultTo(this.now())
      table.primary(['user_id', 'notification_id'])
    })
  }

  async down() {
    this.schema.dropTable('notification_reads')
    this.schema.dropTable('notifications')
    this.schema.dropTable('events')
    this.schema.dropTable('reviews')
    this.schema.dropTable('favorites')
  }
}
