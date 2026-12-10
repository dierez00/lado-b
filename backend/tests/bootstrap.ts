import app from '@adonisjs/core/services/app'
import testUtils from '@adonisjs/core/services/test_utils'
import { apiClient } from '@japa/api-client'
import { assert } from '@japa/assert'
import { pluginAdonisJS } from '@japa/plugin-adonisjs'
import type { Config } from '@japa/runner/types'
import { useDirectory } from './helpers/directory.js'

export const plugins = [assert(), apiClient(), pluginAdonisJS(app)]

export const configureSuite: Config['configureSuite'] = (suite) => {
  if (suite.name === 'functional') {
    suite.setup(() => testUtils.httpServer().start())
    // A TMDB_TOKEN in the developer's .env must not make the tests call TMDB.
    suite.setup(() => { useDirectory(null) })
  }
}
