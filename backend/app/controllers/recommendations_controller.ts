import type { HttpContext } from '@adonisjs/core/http'
import vine from '@vinejs/vine'
import { recommendationsFor } from '../services/recommendations.js'
import { id } from '../validators/engagement.js'

const query = vine.compile(vine.object({ stationId: id().optional() }))

export default class RecommendationsController {
  async show({ auth, request }: HttpContext) {
    const user = auth.getUserOrFail()
    const { stationId } = await query.validate(request.qs())
    return { data: await recommendationsFor(user.id, stationId) }
  }
}
