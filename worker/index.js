import { diagnostic, egressDiagnostic, renderAudioCanary, authorised } from './diagnostics.js'
import { contentResponse } from './content.js'
import { progressResponse } from './progress.js'
import { models } from '../src/gemini.js'
import { readKeys } from '../src/env.js'
import {
  startTrace, providerTrace, finishTrace, idHeader, providerFailure, validProviderBody, receiveClientError,
} from './errors.js'

const gemini = 'https://generativelanguage.googleapis.com/v1beta/'
const groq = 'https://api.groq.com/openai/v1/'
const render = 'https://speakly-gemini-probe-sg.onrender.com/gateway'
function renderSlots(env) {
  const n = Number(env.SPEAKLY_RENDER_GEMINI_SLOTS)
  return /^[a-f0-9]{64}$/.test(env.SPEAKLY_RENDER_CANARY_TOKEN || '') && Number.isInteger(n) && n > 0 && n <= 8 ? n : 0
}
async function activeRender(request, env) {
  const n = renderSlots(env)
  return n && (env.SPEAKLY_GEMINI_RENDER_MODE === 'all' ||
    (env.SPEAKLY_GEMINI_RENDER_MODE === 'owner' && await authorised(request, env))) ? n : 0
}

const maxBody = 20 * 1024 * 1024
const hits = new Map()
let windowEnd = 0
let total = 0

function rateLimited(request) {
  const now = Date.now()
  if (now >= windowEnd) {
    windowEnd = now + 60_000
    hits.clear()
    total = 0
  }
  const ip = request.headers.get('CF-Connecting-IP') || 'unknown'
  const count = hits.get(ip) || 0
  if (count >= 24 || total >= 240) return true
  hits.set(ip, count + 1)
  total++
  return false
}

function keysFromEnvironment(env) {
  const names = (prefix, count) => Array.from({ length: count }, (_, i) => prefix + (i + 1))
  return readKeys(
    [...names('GEMINI_API_KEY_', 8), ...names('GROQ_API_KEY_', 5), 'GROQ_TTS_KEY_INDEX']
      .map((key) => key + '=' + (env[key] || ''))
      .join('\n'),
  )
}

function json(body, status = 200, headers = {}) {
  return Response.json(body, {
    status,
    headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...headers },
  })
}

function providerRequest(provider, url, data) {
  if (provider === 'groq') {
    if (url === groq + 'chat/completions' && data?.model === 'qwen/qwen3.8-27b') {
      if (!Array.isArray(data.messages) || data.messages.length > 8 ||
          !data.messages.every(({ role, content }) =>
            ['system', 'user', 'assistant'].includes(role) &&
            typeof content === 'string' && content.length <= 30_000)) return
      // A single text-only JSON completion is the coach/interview fallback.
      // Reconstruct the allowed fields; never forward arbitrary model options.
      const jsonMode = data.response_format?.type === 'json_object'
      if (jsonMode && (data.messages.length !== 1 || data.messages[0].role !== 'user')) return
      return { model: data.model, messages: data.messages.map(({ role, content }) => ({ role, content })),
        temperature: 0.25, reasoning_effort: 'none',
        ...(jsonMode ? { response_format: { type: 'json_object' }, max_completion_tokens: 2048 }
          : { max_completion_tokens: 420 }) }
    }
    if (url === groq + 'audio/transcriptions' && data?.model === 'whisper-large-v3-turbo' &&
        typeof data.wav === 'string') {
      // Decode on runtimes without the newer Uint8Array.fromBase64 API too.
      const binary = atob(data.wav)
      const wav = new Uint8Array(binary.length)
      for (let i = 0; i < binary.length; i++) wav[i] = binary.charCodeAt(i)
      if (wav.length < 44 || String.fromCharCode(...wav.subarray(0, 4)) !== 'RIFF' ||
          String.fromCharCode(...wav.subarray(8, 12)) !== 'WAVE') return
      const form = new FormData()
      form.append('file', new Blob([wav], { type: 'audio/wav' }), 'recording.wav')
      form.append('model', data.model)
      form.append('language', 'en')
      form.append('response_format', 'verbose_json')
      form.append('timestamp_granularities[]', 'word')
      return form
    }
    if (url === groq + 'audio/speech' && data?.model === 'canopylabs/orpheus-v1-english' &&
        typeof data.input === 'string' && data.input.length <= 200) {
      return { model: data.model, input: data.input, voice: data.voice, response_format: 'wav' }
    }
    return
  }

  if (data === null && /^https:\/\/generativelanguage\.googleapis\.com\/v1beta\/models\?pageSize=1000(?:&pageToken=[a-zA-Z0-9.%_~+-]+)?$/.test(url)) return null
  if (url === gemini + 'auth_tokens' && data?.uses === 1 &&
      data.bidiGenerateContentSetup?.model === 'models/gemini-transcribe-live-1') {
    return {
      uses: 1,
      expireTime: new Date(Date.now() + 5 * 60_000).toISOString(),
      newSessionExpireTime: new Date(Date.now() + 60_000).toISOString(),
      bidiGenerateContentSetup: {
        model: 'models/gemini-transcribe-live-1',
        generationConfig: { responseModalities: ['TEXT'] },
        inputAudioTranscription: { languageCodes: ['en-US'] },
      },
    }
  }
  if (url === gemini + 'interactions' && data?.store === false &&
      ['gemini-transcribe-1', 'gemini-3.8-flash-lite-tts'].includes(data.model)) {
    return { model: data.model, store: false, input: data.input,
      response_format: data.response_format, generation_config: data.generation_config }
  }
  if (models.some((model) => url === gemini + 'models/' + model + ':generateContent') &&
      Array.isArray(data?.contents)) {
    const { responseMimeType, temperature, maxOutputTokens, thinkingConfig } = data.generationConfig || {}
    return {
      contents: data.contents,
      generationConfig: { responseMimeType, temperature, thinkingConfig,
        maxOutputTokens: Number.isInteger(maxOutputTokens) && maxOutputTokens > 0
          ? Math.min(maxOutputTokens, 4096) : 4096 },
    }
  }
}

async function relay(request, keys, trace, env) {
  if (rateLimited(request)) return json({ error: { message: 'Rate limit', quotaScope: 'global' } }, 429, { 'Retry-After': '60' })
  if (!request.body || !request.headers.get('Content-Type')?.startsWith('application/json'))
    return json({ error: { message: 'Expected JSON' } }, 415)
  const reader = request.body.getReader()
  const chunks = []
  let length = 0
  while (true) {
    const { done, value } = await reader.read()
    if (done) break
    length += value.byteLength
    if (length > maxBody) {
      await reader.cancel()
      return json({ error: { message: 'Request too large' } }, 413)
    }
    chunks.push(value)
  }

  let url, provider, key, payload, index, renderMode
  try {
    const input = JSON.parse(await new Blob(chunks).text())
    url = input.url
    const slot = typeof input.slot === 'string' && /^server-(gemini|groq)-([1-9]\d*)$/.exec(input.slot)
    provider = slot?.[1]
    index = slot ? Number(slot[2]) : 0
    renderMode = provider === 'gemini' ? await activeRender(request, env) : 0
    key = !renderMode && slot ? keys[provider][index - 1] : undefined
    if (slot && (renderMode ? index <= renderMode : key) && typeof url === 'string')
      payload = providerRequest(provider, url, input.data)
  } catch {
    return json({ error: { message: 'Invalid request' } }, 400)
  }
  if (payload === undefined) return json({ error: { message: 'Request not allowed' } }, 403)

  providerTrace(trace, url, payload?.model)
  const controller = new AbortController()
  const cancel = () => controller.abort()
  if (request.signal?.aborted) return json({ error: { message: 'Cancelled' } }, 499)
  request.signal?.addEventListener('abort', cancel, { once: true })
  const timeout = setTimeout(cancel, 85_000)
  try {
    const form = payload instanceof FormData
    const useLiveTicket = renderMode && url === gemini + 'auth_tokens'
    const upstream = renderMode ? await fetch(render + (useLiveTicket ? '/live-ticket' : ''), {
      method: 'POST', redirect: 'manual', signal: controller.signal,
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + env.SPEAKLY_RENDER_CANARY_TOKEN },
      body: JSON.stringify(useLiveTicket ? { slot: index } : { route: url.slice(gemini.length), slot: index, data: payload }),
    }) : await fetch(url, {
      method: payload === null ? 'GET' : 'POST',
      redirect: 'manual',
      signal: controller.signal,
      headers: {
        ...(payload !== null && !form ? { 'Content-Type': 'application/json' } : {}),
        ...(provider === 'gemini' ? { 'x-goog-api-key': key } : { Authorization: 'Bearer ' + key }),
      },
      body: form ? payload : payload === null ? undefined : JSON.stringify(payload),
    })
    trace.upstreamStatus = upstream.status
    if (renderMode) trace.gateway = 'render'
    const gatewayId = renderMode ? upstream.headers.get('X-Speakly-Gateway-Id') : null
    if (/^[a-f0-9-]{36}$/.test(gatewayId || '')) trace.gatewayId = gatewayId
    if (upstream.type === 'opaqueredirect' || (upstream.status >= 300 && upstream.status < 400)) {
      trace.reason = 'redirect'
      return json({ error: { message: 'Unexpected provider redirect' } }, 502)
    }
    const retry = upstream.headers.get('Retry-After')
    const seconds = retry && /^\d+$/.test(retry) ? Number(retry) : Math.ceil((Date.parse(retry) - Date.now()) / 1000)
    const headers = Number.isFinite(seconds) && seconds >= 0 ? { 'Retry-After': String(seconds) } : {}
    if (!upstream.ok) return json(await providerFailure(trace, upstream, Boolean(renderMode)), upstream.status, headers)
    trace.stage = 'decode'
    const bytes = await upstream.arrayBuffer()
    const audio = upstream.headers.get('Content-Type')?.startsWith('audio/')
    if (!validProviderBody(bytes, key || env.SPEAKLY_RENDER_CANARY_TOKEN, audio)) {
      trace.reason = 'decode'
      return json({ error: { message: 'Provider unavailable', reason: 'schema' } }, 502)
    }
    return new Response(bytes, {
      headers: {
        'Content-Type': audio ? 'audio/wav' : 'application/json',
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
      },
    })
  } catch {
    if (request.signal?.aborted) return json({ error: { message: 'Cancelled' } }, 499)
    trace.reason = controller.signal.aborted ? 'timeout' : trace.stage === 'decode' ? 'decode' : 'network'
    return json({ error: { message: 'Provider unavailable',
      ...(trace.reason === 'decode' ? { reason: 'schema' } : {}) } }, 502)
  } finally {
    request.signal?.removeEventListener('abort', cancel)
    clearTimeout(timeout)
  }
}

async function captionRelay(request, env, trace) {
  if (!(await activeRender(request, env))) return json({ error: 'not_configured' }, 503)
  if (rateLimited(request)) return json({ error: 'limited' }, 429, { 'Retry-After': '60' })
  if (!request.body || !request.headers.get('Content-Type')?.startsWith('application/json'))
    return json({ error: 'invalid' }, 415)
  const reader = request.body.getReader()
  let length = 0
  const chunks = []
  for (;;) {
    const { done, value } = await reader.read()
    if (done) break
    if ((length += value.length) > 512) { await reader.cancel(); return json({ error: 'invalid' }, 413) }
    chunks.push(value)
  }
  let id, start, full
  try { ({ id, start, full = false } = JSON.parse(await new Blob(chunks).text())) }
  catch { return json({ error: 'invalid' }, 400) }
  if (typeof id !== 'string' || !/^[a-zA-Z0-9_-]{11}$/.test(id) ||
      typeof full !== 'boolean' || !Number.isInteger(start) || start < 0 || start > 604800)
    return json({ error: 'invalid' }, 400)
  const controller = new AbortController()
  const cancel = () => controller.abort()
  if (request.signal?.aborted) return json({ error: 'unavailable' }, 499)
  request.signal?.addEventListener('abort', cancel, { once: true })
  const timer = setTimeout(cancel, 55000)
  trace.gateway = 'render'
  trace.stage = 'upstream'
  try {
    const r = await fetch(render + '/captions', {
      method: 'POST', redirect: 'manual', signal: controller.signal,
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + env.SPEAKLY_RENDER_CANARY_TOKEN },
      body: JSON.stringify({ id, start, full }),
    })
    trace.upstreamStatus = r.status
    if (r.status >= 300 && r.status < 400) return json({ error: 'unavailable' }, 502)
    trace.stage = 'decode'
    const text = await r.text()
    if (text.length > (full ? 5 * 1024 * 1024 : 150000) || text.includes(env.SPEAKLY_RENDER_CANARY_TOKEN))
      return json({ error: 'unavailable' }, 502)
    const raw = JSON.parse(text)
    if (r.status === 200 && raw.source === 'supadata' && Array.isArray(raw.rows) && (!full || raw.full === true))
      return json(raw)
    const allowed = ['no_captions', 'no_english', 'empty_range', 'limited', 'not_configured']
    const retry = r.headers.get('Retry-After')
    return json({ error: allowed.includes(raw.error) ? raw.error : 'unavailable' },
      [404, 429, 503].includes(r.status) ? r.status : 502, /^\d{1,4}$/.test(retry || '') ? { 'Retry-After': retry } : {})
  } catch {
    trace.reason = controller.signal.aborted ? 'timeout' : trace.stage === 'decode' ? 'decode' : 'network'
    return json({ error: 'unavailable' }, request.signal?.aborted ? 499 : 502)
  } finally {
    clearTimeout(timer)
    request.signal?.removeEventListener('abort', cancel)
  }
}

async function dispatch(request, env, url, trace) {
  if (url.pathname === '/__speakly/content') return contentResponse(request, env)
  // Sites dispatch provides the trusted per-Site identity, not a client-supplied owner ID.
  if (url.pathname === '/__speakly/progress')
    return progressResponse(request, env, request.headers.get('oai-authenticated-user-id'))
  if (request.method !== 'POST' || request.headers.get('x-speakly') !== 'personal' ||
      request.headers.get('Origin') !== url.origin ||
      (request.headers.has('Sec-Fetch-Site') && request.headers.get('Sec-Fetch-Site') !== 'same-origin'))
    return json({ error: { message: 'Request not allowed' } }, 403)
  if (url.pathname === '/__speakly/error') {
    const status = url.search ? 400 :
      await receiveClientError(trace, request.headers.get('Content-Type'), request.body)
    return new Response(null, { status, headers: { 'Cache-Control': 'no-store' } })
  }
  const isManagedAI = ['/__speakly/config', '/__speakly/provider', '/__speakly/captions'].includes(url.pathname)
  if (isManagedAI && env.SPEAKLY_AI_OWNER_ONLY === '1') {
    const email = request.headers.get('oai-authenticated-user-email') || ''
    const signedIn = Boolean(request.headers.get('oai-authenticated-user-id'))
    const owner = env.SPEAKLY_DIAGNOSTICS_OWNER_EMAIL?.trim().toLowerCase()
    if (!signedIn || !owner || email.toLowerCase() !== owner) {
      if (url.pathname === '/__speakly/config')
        return json({ gemini: 0, groq: 0, orpheus: 0, geminiRender: false, managedSignIn: !signedIn })
      return json({ error: { message: 'Managed AI is limited to the preview owner' } }, 403)
    }
  }
  if (url.pathname === '/__speakly/config') {
    const { gemini, groq, orpheus } = keysFromEnvironment(env)
    const routed = await activeRender(request, env)
    return json({ gemini: routed || gemini.length, groq: groq.length, orpheus, geminiRender: Boolean(routed) })
  }
  if (url.pathname === '/__speakly/captions') return captionRelay(request, env, trace)
  if (url.pathname === '/__speakly/provider') return relay(request, keysFromEnvironment(env), trace, env)
  return json({ error: { message: 'Not found' } }, 404)
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    if (!url.pathname.startsWith('/__speakly/')) return env.ASSETS.fetch(request)
    if (url.pathname === '/__speakly/diagnostics/render-audio')
      return renderAudioCanary(request, env).catch(() => json({ error: 'internal' }, 500))
    if (url.pathname === '/__speakly/diagnostics/egress')
      return egressDiagnostic(request, env, keysFromEnvironment(env)).catch(() => json({ error: 'internal' }, 500))
    if (url.pathname === '/__speakly/diagnostics/audio') {
      if (url.search) return json({ error: 'invalid_selection' }, 400)
      return diagnostic(request, env, keysFromEnvironment(env)).catch(() => json({ error: 'internal' }, 500))
    }
    const trace = startTrace(url.pathname.slice('/__speakly/'.length))
    let response
    try {
      response = await dispatch(request, env, url, trace)
    } catch {
      trace.reason = request.signal?.aborted ? 'cancelled' : 'internal'
      response = json({ error: { message: 'Request failed' } }, request.signal?.aborted ? 499 : 500)
    }
    response.headers.set(idHeader, trace.requestId)
    finishTrace(trace, response.status)
    return response
  },
}
