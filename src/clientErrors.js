import { validClientError } from './errorCodes.js'

const sent = new Set()
let reset = 0

// No collector on portable/offline builds or third-party hosts. Best effort:
// reporting never retries, reads the reply or blocks the action being diagnosed.
export function reportError(code, operation = 'app', transport = 'browser', status) {
  try {
    if (typeof window === 'undefined' || window.speaklyAudio) return
    const { protocol, hostname, origin } = window.location
    if (origin !== 'http://127.0.0.1:4184' &&
        !(protocol === 'https:' && hostname.endsWith('.chatgpt.site'))) return
    const event = { code, operation, transport, status }
    if (!validClientError(event)) return
    const now = Date.now()
    if (now >= reset) {
      sent.clear()
      reset = now + 60_000
    }
    const body = JSON.stringify(event)
    if (sent.size >= 8 || sent.has(body)) return
    sent.add(body)
    fetch('/__speakly/error', {
      method: 'POST', mode: 'same-origin', credentials: 'omit',
      // Suppress Referer, not Origin: no-referrer policy on a same-origin
      // POST would turn Origin into "null" and fail our server-side guard.
      referrer: '', referrerPolicy: 'strict-origin', redirect: 'error', cache: 'no-store',
      headers: { 'Content-Type': 'application/json', 'x-speakly': 'personal' },
      body, signal: AbortSignal.timeout?.(4000),
    }).catch(() => {})
  } catch {
    // A blocked fetch or unavailable browser API must not cause another error.
  }
}

export function installErrorReports() {
  // Never inspect event.error, event.reason, filenames or stack traces.
  window.addEventListener('error', () => reportError('exception'))
  window.addEventListener('unhandledrejection', () => reportError('rejection'))
}

export async function checkedFetch(url, options, operation, transport) {
  try {
    const response = await fetch(url, options)
    // Handled relay errors already have a server log. Failures before
    // dispatch (e.g. a gateway error) won't have our request identifier.
    if (!response.ok && !options.signal?.aborted &&
        (transport === 'direct' || !response.headers?.has?.('X-Speakly-Request-Id')))
      reportError('http', operation, transport, response.status)
    return response
  } catch (error) {
    if (!options.signal?.aborted) reportError('network', operation, transport)
    throw error
  }
}
