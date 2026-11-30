import vine from '@vinejs/vine'

const email = () => vine.string().trim().email().maxLength(254).toLowerCase()
const displayName = () => vine.string().trim().minLength(1).maxLength(100)

export const registerValidator = vine.compile(vine.object({
  email: email(),
  displayName: displayName(),
  password: vine.string().minLength(12).maxLength(128),
}))

export const loginValidator = vine.compile(vine.object({
  email: email(),
  password: vine.string().minLength(1).maxLength(128),
}))

export const profileValidator = vine.compile(vine.object({
  displayName: displayName().optional(),
  preferredGenreIds: vine.array(vine.number().withoutDecimals().positive()).maxLength(40).optional(),
}))
