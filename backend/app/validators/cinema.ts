import vine from '@vinejs/vine'

const id = () => vine.number().withoutDecimals().positive().max(4294967295)
const dateText = () => vine.string().regex(/^\d{4}-\d{2}-\d{2}$/)
const paging = () => ({
  page: vine.number().positive().withoutDecimals().max(10000).optional(),
  perPage: vine.number().positive().withoutDecimals().max(50).optional(),
})

export const showtimeQuery = vine.compile(vine.object({
  ...paging(), movieId: id().optional(), cinemaId: id().optional(), date: dateText().optional(),
}))
export const reservationsQuery = vine.compile(vine.object({ ...paging(), showtimeId: id().optional() }))
export const reservationInput = vine.compile(vine.object({
  showtimeId: id(),
  seatIds: vine.array(id()).minLength(1).maxLength(12).distinct(),
}))
export const roomInput = vine.compile(vine.object({
  cinemaId: id(),
  name: vine.string().trim().minLength(1).maxLength(80),
  rowCount: vine.number().withoutDecimals().min(1).max(12),
  seatsPerRow: vine.number().withoutDecimals().min(1).max(16),
}))
export const screenInput = vine.compile(vine.object({
  movieId: id(),
  roomId: id(),
  startsAt: vine.string().trim().maxLength(40),
  published: vine.boolean(),
}))
export const movieInput = vine.compile(vine.object({
  title: vine.string().trim().minLength(1).maxLength(255),
  synopsis: vine.string().trim().maxLength(4000).nullable().optional(),
  classification: vine.string().trim().maxLength(20).nullable().optional(),
  releaseDate: dateText().nullable().optional(),
  releaseYear: vine.number().withoutDecimals().min(1888).max(2200).nullable().optional(),
  runtimeMinutes: vine.number().withoutDecimals().min(1).max(600).nullable().optional(),
  genreIds: vine.array(id()).maxLength(20).distinct().optional(),
}))
