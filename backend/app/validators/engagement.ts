import vine from '@vinejs/vine'

export const id = () => vine.number().withoutDecimals().positive().max(4294967295)

export const pagination = {
  page: vine.number().withoutDecimals().positive().max(10000).optional(),
  perPage: vine.number().withoutDecimals().positive().max(50).optional(),
}

export const pageValidator = vine.compile(vine.object(pagination))
export const listFavoritesValidator = vine.compile(vine.object({ ...pagination, movieId: id().optional() }))
export const favoriteValidator = vine.compile(vine.object({ movieId: id() }))
export const reviewValidator = vine.compile(vine.object({
  movieId: id(),
  rating: vine.number().withoutDecimals().min(1).max(5),
  body: vine.string().trim().minLength(1).maxLength(2000),
}))

export const eventTypes = ['festival', 'premiere', 'marathon', 'special-screening'] as const
export const eventValidator = vine.compile(vine.object({
  title: vine.string().trim().minLength(1).maxLength(160),
  description: vine.string().trim().minLength(1).maxLength(2000),
  type: vine.enum(eventTypes),
  venue: vine.string().trim().minLength(1).maxLength(160),
  startsAt: vine.string().trim().maxLength(40),
}))
