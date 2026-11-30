import { test } from '@japa/runner'
import { createTrustProxy } from '../../config/app.js'
import { resolveDatabaseSettings } from '../../config/database.js'

test('production prefers DB_* and falls back to the Railway MYSQL* names', ({ assert }) => {
  const railway = { MYSQLHOST: 'mysql.railway.internal', MYSQLPORT: 3306, MYSQLUSER: 'u', MYSQLPASSWORD: 'p', MYSQLDATABASE: 'railway' }
  assert.deepEqual(resolveDatabaseSettings(true, railway), {
    host: 'mysql.railway.internal', port: 3306, user: 'u', password: 'p', database: 'railway',
  })
  assert.deepEqual(resolveDatabaseSettings(true, { ...railway, DB_HOST: 'db.example.invalid', DB_PORT: 3307 }), {
    host: 'db.example.invalid', port: 3307, user: 'u', password: 'p', database: 'railway',
  })
  assert.throws(() => resolveDatabaseSettings(true, { MYSQLHOST: 'h' }), /DB_PORT, DB_USER, DB_PASSWORD, DB_DATABASE/)
})

test('development and test ignore the MYSQL* names', ({ assert }) => {
  const railway = { MYSQLHOST: 'mysql.railway.internal', MYSQLPORT: 3306, MYSQLUSER: 'u', MYSQLPASSWORD: 'p', MYSQLDATABASE: 'railway' }
  assert.throws(() => resolveDatabaseSettings(false, railway), /DB_HOST, DB_PORT, DB_USER, DB_PASSWORD, DB_DATABASE/)
  assert.deepEqual(resolveDatabaseSettings(false, { ...railway, DB_HOST: '127.0.0.1', DB_PORT: 3307, DB_USER: 'l', DB_PASSWORD: 'x', DB_DATABASE: 'lado_b' }), {
    host: '127.0.0.1', port: 3307, user: 'l', password: 'x', database: 'lado_b',
  })
})

test('the proxy trust callback honors only the configured number of hops', ({ assert }) => {
  const behindOneProxy = createTrustProxy(1)
  assert.isTrue(behindOneProxy('100.64.0.2', 0), 'the direct peer is the platform proxy')
  assert.isFalse(behindOneProxy('203.0.113.9', 1), 'a client-supplied forwarded hop is not trusted')
  const direct = createTrustProxy(0)
  assert.isFalse(direct('100.64.0.2', 0))
  assert.isTrue(direct('127.0.0.1', 0), 'loopback stays trusted')
})
