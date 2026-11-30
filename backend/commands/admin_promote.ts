import { BaseCommand, args } from '@adonisjs/core/ace'
import type { CommandOptions } from '@adonisjs/core/types/ace'
import User from '#models/user'

export default class AdminPromote extends BaseCommand {
  static commandName = 'admin:promote'
  static description = 'Promote an existing registered account from the trusted backend console'
  static options: CommandOptions = { startApp: true }

  @args.string({ description: 'Email of the existing account' })
  declare email: string

  async run() {
    const user = await User.findBy('email', this.email.trim().toLowerCase())
    if (!user) {
      this.logger.error('No matching account. Register it before assigning the role.')
      this.exitCode = 1
      return
    }
    await user.merge({ role: 'admin' }).save()
    this.logger.success('Administrator access is enabled for the existing account.')
  }
}
