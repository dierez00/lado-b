import { test } from '@japa/runner'

test('reports readiness using the migrated MySQL schema', async ({ client }) => {
  const response = await client.get('/health')

  response.assertStatus(200)
  response.assertHeader('cache-control', 'no-store')
  response.assertBody({ data: { status: 'ready' } })
})
