import db from '@adonisjs/lucid/services/db'

export class SyncInProgressError extends Error {
  constructor() {
    super('Another catalog sync is already running.')
  }
}

const LOCK = ':catalog-sync'

/**
 * Runs `work` while holding a MySQL named lock, so two syncs (a deploy and the
 * daily cron, say) never overlap. It fails at once instead of waiting.
 *
 * Named locks belong to a connection and the transaction pins one, while `work`
 * uses the rest of the pool. MySQL frees the lock when that connection closes, so
 * a killed process cannot leave it stuck. The database name scopes it, because
 * lock names are shared by the whole server.
 */
export async function withSyncLock<T>(work: () => Promise<T>): Promise<T> {
  return db.transaction(async (trx) => {
    const [rows] = await trx.rawQuery('SELECT GET_LOCK(CONCAT(DATABASE(), ?), 0) AS acquired', [LOCK])
    if (Number(rows[0].acquired) !== 1) throw new SyncInProgressError()
    try {
      return await work()
    } finally {
      await trx.rawQuery('SELECT RELEASE_LOCK(CONCAT(DATABASE(), ?))', [LOCK])
    }
  })
}
