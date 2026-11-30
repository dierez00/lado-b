import { configure, processCLIArgs, run } from '@japa/runner'
import { createIgnitor, fail } from './ignitor.js'

process.env.NODE_ENV = 'test'

createIgnitor()
  .testRunner()
  .configure(async (app) => {
    const config = await import('../tests/bootstrap.js')
    processCLIArgs(process.argv.slice(2))
    configure({
      ...app.rcFile.tests,
      ...config,
      teardown: [() => app.terminate()],
    })
  })
  .run(() => run())
  .catch(fail)
