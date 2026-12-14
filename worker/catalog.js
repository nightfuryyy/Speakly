// Standalone catalog + static assets. On an existing Speakly Site, add the
// contentResponse branch before the AI handler instead of replacing that Worker.
import { contentResponse } from './content.js'

export default {
  fetch(request, env) {
    if (new URL(request.url).pathname === '/__speakly/content') return contentResponse(request, env)
    return env.ASSETS.fetch(request)
  },
}
