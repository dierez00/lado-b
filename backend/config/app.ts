import env from '#start/env'
import { Secret } from '@adonisjs/core/helpers'
import { defineConfig } from '@adonisjs/core/http'
import app from '@adonisjs/core/services/app'

const rawAppKey = env.get('APP_KEY')
if (env.get('NODE_ENV') === 'production' && rawAppKey.length < 32) {
  throw new Error('APP_KEY must have at least 32 characters in production.')
}
export const appKey = new Secret(rawAppKey)

/**
 * Behind Railway's edge proxy the socket peer is the proxy, so the client IP
 * (used by the login and register throttles) comes from X-Forwarded-For. Trust
 * only the configured number of hops (default: 1 in production, 0 otherwise),
 * so a client cannot spoof the address by sending its own header. Loopback
 * peers are always trusted, matching the framework default.
 */
const loopback = new Set(['127.0.0.1', '::1', '::ffff:127.0.0.1'])
export const createTrustProxy = (hops: number) => (address: string, distance: number) =>
  distance < hops || loopback.has(address)
const trustProxy = createTrustProxy(env.get('TRUST_PROXY_HOPS') ?? (env.get('NODE_ENV') === 'production' ? 1 : 0))

export const http = defineConfig({
  generateRequestId: true,
  allowMethodSpoofing: false,
  trustProxy,
  cookie: {
    httpOnly: true,
    secure: app.inProduction,
    sameSite: 'lax',
  },
})
