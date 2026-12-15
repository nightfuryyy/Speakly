import { providerDetails, providerOperation, validClientError } from '../src/errorCodes.js'
import { models } from '../src/gemini.js'
import { geminiQuotaScope } from '../src/quota.js'
import { transcriptionReason } from '../src/transcription.js'

const routes = new Set(['config', 'provider', 'content', 'progress', 'study', 'error'])
export const idHeader = 'X-Speakly-Request-Id'

export function startTrace(route) {
  return {
    requestId: crypto.randomUUID(), started: Date.now(),
    operation: routes.has(route) ? route : 'unknown', stage: 'request',
  }
}

// Only call after relay allowlist validation. In particular, never log
// unrecognized model strings or query parameters such as pageToken.
export function providerTrace(trace, url, model) {
  trace.operation = providerOperation(url, model)
  if (trace.operation === 'gemini_generate')
    trace.model = models.find(m => url === 'https://generativelanguage.googleapis.com/v1beta/models/' + m + ':generateContent')
  trace.stage = 'upstream'
}

// Per isolate. Bound unsolicited traffic independently of AI quotas. Invalid
// client reports never produce a log, even when rejected by the origin guard.
function budget(limit) {
  let reset = 0, count = 0
  return () => {
    if (Date.now() >= reset) {
      count = 0
      reset = Date.now() + 60_000
    }
    return ++count <= limit
  }
}
const clientBudget = budget(60), requestBudget = budget(16), upstreamBudget = budget(240)

const httpReason = status => ({
  400: 'bad_request', 401: 'unauthorized', 403: 'forbidden', 404: 'not_found',
  413: 'too_large', 415: 'media_type', 429: 'rate_limit', 504: 'timeout',
}[status] || (status >= 500 ? 'unavailable' : 'http'))

export function finishTrace(trace, status) {
  const client = trace.client
  if (trace.operation === 'error') {
    if (!client || status !== 204) return
  } else {
    if (status < 400 || status === 499) return
    if (trace.stage === 'request' ? !requestBudget() : !upstreamBudget()) return
  }
  const operation = client?.operation ?? trace.operation
  const [provider, model] = providerDetails(operation)
  // Build a fresh record from closed fields. Never stringify a trace, error,
  // request, owner, IP, key slot, header, response or arbitrary client data.
  console.error(JSON.stringify({
    event: 'speakly.error', time: new Date().toISOString(), requestId: trace.requestId,
    source: client ? 'client' : 'server',
    transport: client?.transport ?? (provider ? 'relay' : 'api'),
    stage: client ? 'browser' : trace.stage, operation, provider, model: model ?? trace.model,
    status: client ? client.status : status, upstreamStatus: trace.upstreamStatus,
    reason: client?.code === 'http' ? httpReason(client.status) : client?.code ?? trace.reason ?? httpReason(status),
    quotaScope: trace.quotaScope,
    gateway: trace.gateway, gatewayId: trace.gatewayId,
    durationMs: client ? undefined : Math.max(0, Date.now() - trace.started),
  }))
}

// Both adapters have already checked POST, Origin, Sec-Fetch-Site and the
// private header. Bound the streaming read even without Content-Length.
export async function receiveClientError(trace, type, stream) {
  if (!clientBudget()) return 429
  if (!stream || !/^application\/json(?:;\s*charset=utf-8)?$/i.test(type || '')) return 415
  try {
    const data = new Uint8Array(192)
    const reader = stream.getReader()
    let offset = 0
    while (true) {
      const { value, done } = await reader.read()
      if (done) break
      if (offset + value.byteLength > data.length) {
        void reader.cancel().catch(() => {})
        return 413
      }
      data.set(value, offset)
      offset += value.byteLength
    }
    const event = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(data.subarray(0, offset)))
    if (!validClientError(event)) return 400
    trace.client = event
    return 204
  } catch {
    return 400
  }
}

// Preserve the relay's sanitized response contract for retry/ASR recovery.
// A provider error can echo private prompts, audio or even credentials.
export async function providerFailure(trace, response, managedGateway = false) {
  const info = await response.json().catch(() => null)
  const error = info?.error
  const message = typeof error?.message === 'string' && /terms acceptance/i.test(error.message)
    ? 'terms acceptance'
    : /API_KEY_INVALID|API key not valid/i.test(JSON.stringify(info)) ? 'API_KEY_INVALID'
      : 'Provider request failed'
  const details = Array.isArray(error?.details) ? error.details : []
  const retry = details.find(d => typeof d?.retryDelay === 'string' && /^\d+(\.\d+)?s$/.test(d.retryDelay))
  const reason = trace.operation?.startsWith('gemini_')
    ? transcriptionReason(info) : undefined
  const quotaScope = response.status === 429 && trace.operation?.startsWith('gemini_')
    ? managedGateway && ['model', 'project', 'global'].includes(error?.quotaScope)
      ? error.quotaScope : geminiQuotaScope(info, trace.model) : undefined
  trace.quotaScope = quotaScope
  trace.reason = reason || (message === 'terms acceptance' ? 'terms'
    : message === 'API_KEY_INVALID' ? 'key' : !info ? 'decode' : httpReason(response.status))
  return { error: { message, reason, quotaScope, details: retry ? [{ retryDelay: retry.retryDelay }] : [] } }
}

// Providers sometimes return an HTML gateway page or a truncated JSON body
// with HTTP 200. Never pass such responses (or an echoed key) on to a learner.
export function validProviderBody(bytes, key, audio) {
  const text = new TextDecoder().decode(bytes)
  if (key && text.includes(key)) return false
  if (audio) {
    // The binary RIFF size is not text. UTF-8 decoding it can shift WAVE.
    const wav = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes)
    return wav.length >= 44 && String.fromCharCode(...wav.subarray(0, 4)) === 'RIFF' &&
      String.fromCharCode(...wav.subarray(8, 12)) === 'WAVE'
  }
  try {
    const value = JSON.parse(text)
    return !!value && typeof value === 'object' && !Array.isArray(value)
  } catch {
    return false
  }
}
