import { randomUUID } from 'node:crypto'
import db from '@adonisjs/lucid/services/db'
import { test } from '@japa/runner'

const password = 'test-only valid password'

test('normalizes accounts, enforces ownership, hashes credentials and revokes just the current token', async ({ client, assert }) => {
  const email = `account-${randomUUID()}@example.invalid`
  const otherEmail = `account-${randomUUID()}@example.invalid`
  const [genre] = await db.table('genres').insert({ name: `Account genre ${randomUUID()}` })

  try {
    const anonymous = await client.get('/users/me')
    anonymous.assertStatus(401)

    const registration = await client.post('/auth/register').json({
      email: email.toUpperCase(), displayName: 'First Member', password, role: 'admin',
    })
    registration.assertStatus(201)
    const { account, token } = registration.body().data
    assert.equal(account.email, email)
    assert.equal(account.role, 'member')
    assert.isFalse('passwordHash' in account)
    const user = await db.from('users').where('id', account.id).firstOrFail()
    const storedToken = await db.from('auth_access_tokens').where('tokenable_id', account.id).firstOrFail()
    assert.notEqual(user.password_hash, password)
    assert.notEqual(storedToken.hash, token)

    const duplicate = await client.post('/auth/register').json({
      email, displayName: 'Again', password,
    })
    duplicate.assertStatus(409)

    const otherRegistration = await client.post('/auth/register').json({
      email: otherEmail, displayName: 'Other Member', password,
    })
    otherRegistration.assertStatus(201)
    const other = otherRegistration.body().data
    const update = await client.patch('/users/me')
      .header('Authorization', `Bearer ${token}`)
      .json({
        userId: other.account.id,
        role: 'admin',
        displayName: 'Updated Member',
        preferredGenreIds: [genre, genre],
      })
    update.assertStatus(200)
    assert.deepInclude(update.body().data, {
      id: account.id, role: 'member', displayName: 'Updated Member', preferredGenreIds: [genre],
    })
    const readOther = await client.get('/users/me').header('Authorization', `Bearer ${other.token}`)
    assert.deepInclude(readOther.body().data, {
      id: other.account.id, displayName: 'Other Member', preferredGenreIds: [],
    })

    const invalid = await client.patch('/users/me')
      .header('Authorization', `Bearer ${token}`)
      .json({ displayName: 'Must roll back', preferredGenreIds: [2147483647] })
    invalid.assertStatus(422)
    const stillCurrent = await client.get('/users/me').header('Authorization', `Bearer ${token}`)
    assert.equal(stillCurrent.body().data.displayName, 'Updated Member')
    assert.deepEqual(stillCurrent.body().data.preferredGenreIds, [genre])

    const badPassword = await client.post('/auth/login').json({ email, password: 'wrong password' })
    const missingAccount = await client.post('/auth/login').json({
      email: 'missing@example.invalid', password: 'wrong password',
    })
    badPassword.assertStatus(401)
    missingAccount.assertStatus(401)
    assert.deepEqual(badPassword.body(), missingAccount.body())

    const signin = await client.post('/auth/login').json({ email, password })
    signin.assertStatus(200)
    const otherToken = signin.body().data.token
    const logout = await client.post('/auth/logout').header('Authorization', `Bearer ${token}`)
    logout.assertStatus(204)
    const revoked = await client.get('/users/me').header('Authorization', `Bearer ${token}`)
    revoked.assertStatus(401)
    const retained = await client.get('/users/me').header('Authorization', `Bearer ${otherToken}`)
    retained.assertStatus(200)
  } finally {
    await db.from('users').whereIn('email', [email, otherEmail]).delete()
    await db.from('genres').where('id', genre).delete()
  }
})

test('requires valid form fields and throttles repeated login attempts', async ({ client, assert }) => {
  const shortPassword = await client.post('/auth/register').json({
    email: 'not-an-email', displayName: '  ', password: 'short',
  })
  shortPassword.assertStatus(422)
  assert.equal(shortPassword.body().error.code, 'VALIDATION_FAILED')

  let hitLimit = false
  for (let attempt = 0; attempt < 13; attempt++) {
    const response = await client.post('/auth/login').json({ email: 'unknown@example.invalid', password })
    if (response.status() === 429) {
      assert.equal(response.body().error.code, 'RATE_LIMITED')
      hitLimit = true
      break
    }
    response.assertStatus(401)
  }
  assert.isTrue(hitLimit)
})
