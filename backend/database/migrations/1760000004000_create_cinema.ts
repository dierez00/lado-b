import { BaseSchema } from '@adonisjs/lucid/schema'

export default class extends BaseSchema {
  async up() {
    this.schema.createTable('cinemas', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.string('name', 100).notNullable().unique()
      table.string('city', 100).notNullable()
      table.string('time_zone', 80).notNullable()
    })
    this.schema.createTable('rooms', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.integer('cinema_id').unsigned().notNullable().references('cinemas.id')
      table.string('name', 80).notNullable()
      table.tinyint('row_count').unsigned().notNullable()
      table.tinyint('seats_per_row').unsigned().notNullable()
      table.unique(['cinema_id', 'name'])
    })
    this.schema.createTable('seats', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.integer('room_id').unsigned().notNullable().references('rooms.id').onDelete('CASCADE')
      table.string('row_label', 2).notNullable()
      table.tinyint('seat_number').unsigned().notNullable()
      table.unique(['room_id', 'row_label', 'seat_number'])
      table.unique(['id', 'room_id'])
    })
    this.schema.createTable('showtimes', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.string('seed_key', 100).nullable().unique()
      table.integer('movie_id').unsigned().notNullable().references('movies.id')
      table.integer('room_id').unsigned().notNullable().references('rooms.id')
      table.dateTime('starts_at').notNullable()
      table.boolean('published').notNullable().defaultTo(false)
      table.unique(['room_id', 'starts_at'])
      table.unique(['id', 'room_id'])
      table.index(['movie_id', 'published', 'starts_at'])
      table.index(['published', 'starts_at'])
    })
    this.schema.createTable('reservations', (table) => {
      table.engine('InnoDB')
      table.increments('id')
      table.integer('user_id').unsigned().notNullable().references('users.id')
      table.integer('showtime_id').unsigned().notNullable().references('showtimes.id')
      table.dateTime('created_at').notNullable()
      table.index(['user_id', 'id'])
      table.unique(['id', 'showtime_id'])
    })
    this.schema.createTable('reservation_seats', (table) => {
      table.engine('InnoDB')
      table.integer('reservation_id').unsigned().notNullable()
      table.integer('showtime_id').unsigned().notNullable()
      table.integer('seat_id').unsigned().notNullable()
      table.integer('room_id').unsigned().notNullable()
      table.primary(['reservation_id', 'seat_id'])
      table.unique(['showtime_id', 'seat_id'], { indexName: 'reservation_seats_showtime_seat_unique' })
      table.foreign(['reservation_id', 'showtime_id'], 'reservation_seats_parent_fk')
        .references(['id', 'showtime_id']).inTable('reservations').onDelete('CASCADE')
      table.foreign(['showtime_id', 'room_id'], 'reservation_seats_showtime_room_fk')
        .references(['id', 'room_id']).inTable('showtimes')
      table.foreign(['seat_id', 'room_id'], 'reservation_seats_seat_room_fk')
        .references(['id', 'room_id']).inTable('seats')
    })
  }

  async down() {
    for (const table of ['reservation_seats', 'reservations', 'showtimes', 'seats', 'rooms', 'cinemas']) {
      this.schema.dropTable(table)
    }
  }
}
