import { Exception } from '@adonisjs/core/exceptions'

export class ApiError extends Exception {
  constructor(status: number, code: string, message: string) {
    super(message, { status, code })
  }
}

export function isDuplicate(error: unknown) {
  return typeof error === 'object' && error !== null &&
    'code' in error && error.code === 'ER_DUP_ENTRY'
}
