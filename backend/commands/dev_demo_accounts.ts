import { BaseCommand } from '@adonisjs/core/ace'
import type { CommandOptions } from '@adonisjs/core/types/ace'
import env from '#start/env'
import User from '#models/user'

export const DEMO_ACCOUNTS = [
  { email: 'demo.member@example.invalid', displayName: 'Demo member', role: 'member' },
  { email: 'demo.admin@example.invalid', displayName: 'Demo administrator', role: 'admin' },
] as const

const DEFAULT_DEMO_PASSWORD = 'lado-b-demo-2030'

export default class DevDemoAccounts extends BaseCommand {
  static commandName = 'dev:demo-accounts'
  static description = 'Create or reset the fictional demo member and administrator (development only)'
  static options: CommandOptions = { startApp: true }

  async run() {
    if (this.app.inProduction || env.get('NODE_ENV') === 'production') {
      this.logger.error('Demo accounts are for local development only. Refusing to run in production.')
      this.exitCode = 1
      return
    }
    const password = env.get('DEMO_PASSWORD') || DEFAULT_DEMO_PASSWORD
    if (password.length < 12) {
      this.logger.error('DEMO_PASSWORD must have at least 12 characters.')
      this.exitCode = 1
      return
    }
    for (const account of DEMO_ACCOUNTS) {
      const existing = await User.findBy('email', account.email)
      if (existing) {
        await existing.merge({ displayName: account.displayName, role: account.role, passwordHash: password }).save()
      } else {
        await User.create({ ...account, passwordHash: password })
      }
      this.logger.success(`Demo ${account.role} ready: ${account.email}`)
    }
  }
}
