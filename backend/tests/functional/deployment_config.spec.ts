import { spawnSync } from 'node:child_process'
import { chmodSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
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

/** Runs docker-entrypoint.sh with a fake `node` that logs its arguments and fails chosen commands. */
function runEntrypoint(env: Record<string, string>, failing: string) {
  const dir = mkdtempSync(join(tmpdir(), 'entrypoint-'))
  const log = join(dir, 'calls.log')
  writeFileSync(join(dir, 'node'),
    `#!/bin/sh\necho "$*" >> '${log}'\ncase "$*" in *${failing}*) exit 1;; esac\nexit 0\n`)
  chmodSync(join(dir, 'node'), 0o755)
  const result = spawnSync('sh', [join(process.cwd(), 'docker-entrypoint.sh')], {
    env: { PATH: `${dir}:${process.env.PATH}`, ...env }, encoding: 'utf8',
  })
  return { status: result.status, stderr: result.stderr, calls: readFileSync(log, 'utf8').trim().split('\n') }
}

test('the entrypoint syncs the catalog only on request and starts even when TMDB is down', ({ assert }) => {
  const plain = runEntrypoint({}, 'never-matches')
  assert.equal(plain.status, 0)
  assert.deepEqual(plain.calls, ['ace migration:run --force', 'bin/server.js'])

  const synced = runEntrypoint({ RUN_CATALOG_SYNC: 'true' }, 'never-matches')
  assert.deepEqual(synced.calls, [
    'ace migration:run --force', 'ace catalog:sync', 'ace showtimes:generate --days 7', 'bin/server.js',
  ])

  const down = runEntrypoint({ RUN_CATALOG_SYNC: 'true' }, 'catalog:sync')
  assert.equal(down.status, 0)
  assert.match(down.stderr, /catalog:sync failed/)
  assert.equal(down.calls.at(-1), 'bin/server.js')
})

test('the Railway cron service config runs the sync then the generator on a schedule', ({ assert }) => {
  const config = JSON.parse(readFileSync(join(process.cwd(), 'railway.cron.json'), 'utf8'))
  assert.match(config.deploy.cronSchedule, /^(\S+ ){4}\S+$/)
  assert.include(config.deploy.startCommand, 'node ace catalog:sync && node ace showtimes:generate --days 7')
  assert.isUndefined(config.deploy.healthcheckPath)
  assert.equal(config.deploy.restartPolicyType, 'NEVER')
})
