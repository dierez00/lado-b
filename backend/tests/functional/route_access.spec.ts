import { randomUUID } from 'node:crypto'
import router from '@adonisjs/core/services/router'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import User from '#models/user'

/**
 * Every route is private unless it is listed here, so a new route that forgets
 * its middleware fails this test instead of shipping unprotected.
 */
const PUBLIC = [
  'GET /health', 'POST /auth/register', 'POST /auth/login',
  'GET /movies', 'GET /movies/upcoming', 'GET /movies/search', 'POST /movies/import', 'GET /movies/:id',
  'GET /movies/:id/reviews', 'GET /movies/:id/soundtracks', 'GET /genres',
  'GET /events', 'GET /events/:id', 'GET /cinemas', 'GET /showtimes', 'GET /showtimes/:id/seats',
  'GET /radio/stations', 'GET /radio/stations/:id/program',
]
const isAdmin = (route: string) => route.includes(' /admin/') || route === 'POST /events'

function routes() {
  return Object.values(router.toJSON()).flat().flatMap((route) =>
    route.methods.filter((method) => method !== 'HEAD').map((method) => `${method} ${route.pattern}`))
}

async function account(role: 'member' | 'admin') {
  const user = await User.create({
    email: `access-${randomUUID()}@example.invalid`, displayName: 'Route access fixture',
    passwordHash: 'valid temporary integration password', role,
  })
  const token = await User.accessTokens.create(user)
  return { id: user.id, bearer: `Bearer ${token.value!.release()}` }
}

test('every route outside the public list rejects guests, and admin routes reject members', async ({ client, assert }) => {
  const member = await account('member')
  const admin = await account('admin')
  const all = routes()
  // An ID that no row uses: a missing guard must not be able to change data.
  const call = (route: string, bearer?: string) => {
    const [method, pattern] = route.split(' ') as [string, string]
    const request = client.request(pattern.replace(':id', '4294967295'), method)
    return bearer ? request.header('Authorization', bearer) : request
  }
  try {
    assert.empty(PUBLIC.filter((route) => !all.includes(route)), 'the public list names only real routes')
    const guarded = all.filter((route) => !PUBLIC.includes(route))
    assert.isAbove(guarded.length, 20)
    for (const route of guarded) {
      const guest = await call(route)
      assert.equal(guest.status(), 401, `${route} as a guest`)
      assert.equal(guest.body().error.code, 'UNAUTHORIZED', route)
      assert.equal(guest.header('cache-control'), 'no-store', route)
    }
    for (const route of guarded.filter(isAdmin)) {
      const denied = await call(route, member.bearer)
      assert.equal(denied.status(), 403, `${route} as a member`)
      assert.equal(denied.body().error.code, 'FORBIDDEN', route)
      const allowed = await call(route, admin.bearer)
      assert.notInclude([401, 403], allowed.status(), `${route} as an admin`)
    }
  } finally {
    await db.from('users').whereIn('id', [member.id, admin.id]).delete()
  }
})

test('a forged or revoked token is rejected and a member read is never cached', async ({ client, assert }) => {
  const member = await account('member')
  try {
    ;(await client.get('/users/me').header('Authorization', 'Bearer oat_forged.token')).assertStatus(401)
    const profile = await client.get('/users/me').header('Authorization', member.bearer)
    profile.assertStatus(200)
    assert.equal(profile.header('cache-control'), 'no-store')
    ;(await client.post('/auth/logout').header('Authorization', member.bearer)).assertStatus(204)
    ;(await client.get('/users/me').header('Authorization', member.bearer)).assertStatus(401)
  } finally {
    await db.from('users').where('id', member.id).delete()
  }
})
