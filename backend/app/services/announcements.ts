import type { TransactionClientContract } from '@adonisjs/lucid/types/database'

export async function syncAnnouncement(
  trx: TransactionClientContract,
  kind: 'event' | 'release',
  sourceId: number,
  title: string | null,
) {
  if (title === null) {
    await trx.from('notifications').where({ kind, source_id: sourceId }).delete()
    return
  }
  // Refresh copy without resetting the ID, publication time, or read state.
  await trx.knexQuery().table('notifications').insert({
    kind,
    source_id: sourceId,
    title,
    created_at: trx.knexClient.raw('UTC_TIMESTAMP()'),
  }).onConflict(['kind', 'source_id']).merge(['title'])
}
