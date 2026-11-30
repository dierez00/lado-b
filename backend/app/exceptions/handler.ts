import { ExceptionHandler, type HttpContext } from '@adonisjs/core/http'
import { ApiError } from './api_error.js'

export default class HttpExceptionHandler extends ExceptionHandler {
  async report(error: unknown, { logger }: HttpContext) {
    const failure = error as { status?: number; code?: unknown } | null
    if (typeof failure?.status === 'number' && failure.status < 500) return
    const code = typeof failure?.code === 'string' && /^[A-Z][A-Z0-9_]{2,80}$/.test(failure.code)
      ? failure.code : 'INTERNAL_ERROR'
    // DB driver error strings contain SQL values; never log the raw exception.
    logger.error({ code }, 'Request failed')
  }

  async handle(error: unknown, { response }: HttpContext) {
    response.header('Cache-Control', 'no-store')
    if (error instanceof ApiError) {
      return response.status(error.status).send({ error: { code: error.code, message: error.message } })
    }

    const failure = error as { status?: number; code?: string; messages?: unknown }
    const status = failure?.status
    if (status === 422 && failure.code === 'E_VALIDATION_ERROR') {
      return response.status(422).send({
        error: { code: 'VALIDATION_FAILED', message: 'Check the submitted fields.', details: failure.messages },
      })
    }

    switch (status) {
      case 400:
        return response.status(400).send({ error: { code: 'BAD_REQUEST', message: 'Request data could not be read.' } })
      case 401:
        return response.status(401).send({ error: { code: 'UNAUTHORIZED', message: 'Sign in to continue.' } })
      case 403:
        return response.status(403).send({ error: { code: 'FORBIDDEN', message: 'That action is not allowed.' } })
      case 404:
        return response.status(404).send({ error: { code: 'NOT_FOUND', message: 'That item was not found.' } })
      case 413:
        return response.status(413).send({ error: { code: 'REQUEST_TOO_LARGE', message: 'The request is too large.' } })
      case 429:
        return response.status(429).send({ error: { code: 'RATE_LIMITED', message: 'Too many attempts. Try again in a minute.' } })
      default:
        return response.status(500).send({ error: { code: 'INTERNAL_ERROR', message: 'An unexpected error occurred.' } })
    }
  }
}
