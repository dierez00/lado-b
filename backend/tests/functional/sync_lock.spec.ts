import ace from '@adonisjs/core/services/ace'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'
import { syncCatalog, type TmdbSource } from '../../app/services/catalog_sync.js'
import { SyncInProgressError, withSyncLock } from '../../app/services/sync_lock.js'
import { preserveCatalog } from '../helpers/catalog.js'

const options = { pages: 1, region: 'MX', log: { info() {}, warning() {} } }

function emptySource(genres: TmdbSource['genres']): TmdbSource {
  const list = async () => ({ ids: [], totalPages: 1 })
  return { label: 'fake', nowPlaying: list, upcoming: list, genres, details: async () => ({}) }
}

test.group('Catalog sync lock', (group) => {
  group.each.setup(preserveCatalog)

  test('a second sync is refused while one runs, before it calls TMDB, and works afterwards', async ({ assert }) => {
    let started!: () => void
    let finish!: () => void
    const running = new Promise<void>((resolve) => { started = resolve })
    const gate = new Promise<void>((resolve) => { finish = resolve })
    const first = syncCatalog(emptySource(async () => {
      started()
      await gate
      return []
    }), options)
    let calls = 0
    const counted = emptySource(async () => {
      calls++
      return []
    })
    try {
      await running
      await assert.rejects(() => syncCatalog(counted, options), SyncInProgressError)
      assert.equal(calls, 0)
    } finally {
      finish()
      await first
    }
    await syncCatalog(counted, options)
    assert.equal(calls, 1)
  })

  test('a failed sync releases the lock', async ({ assert }) => {
    const broken = emptySource(async () => { throw new Error('TMDB is down') })
    await assert.rejects(() => syncCatalog(broken, options), 'TMDB is down')
    assert.equal(await withSyncLock(async () => 'free'), 'free')
  })

  test('catalog:sync skips quietly, without failing the cron job, when another sync runs', async ({ assert }) => {
    const films = async () => (await db.from('movies').orderBy('id').select('id', 'synced_at'))
    const before = await films()
    const command = await withSyncLock(() => ace.exec('catalog:sync', ['--fixtures']))
    assert.oneOf(command.exitCode, [undefined, 0])
    assert.deepEqual(await films(), before)
  })
})
