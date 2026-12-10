import app from '@adonisjs/core/services/app'
import type { TmdbClient } from '../../app/services/catalog_sync.js'
import { MovieDirectory } from '../../app/services/movie_directory.js'

/** Answers TMDB lookups with `client` (null: unavailable), with a cache of its own. */
export function useDirectory(client: TmdbClient | null) {
  const directory = new MovieDirectory(client, new Map())
  app.container.swap(MovieDirectory, () => directory)
}
