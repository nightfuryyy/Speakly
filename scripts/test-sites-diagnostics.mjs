// Run after build-sites.mjs. Exercise the shipped handler, not a test route;
// all upstream responses and environment bindings are synthetic.
import assert from 'node:assert/strict'
import worker from '../dist/server/index.js'

const origin = 'https://fixture.chatgpt.site'
const id = 'X-Speakly-Request-Id'
const privateValue = 'do-not-output-this'
const env = { GEMINI_API_KEY_1: 'AQ.' + privateValue, GROQ_API_KEY_1: 'gsk_' + privateValue }
const headers = { origin, 'Content-Type': 'application/json', 'x-speakly': 'personal',
  'CF-Connecting-IP': '192.0.2.123', 'oai-authenticated-user-id': privateValue, [id]: privateValue }
const google = 'https://generativelanguage.googleapis.com/v1beta/'
const input = { slot: 'server-gemini-1', url: google + 'interactions',
  data: { model: 'gemini-transcribe-1', store: false, input: [{ data: privateValue }] } }
const lines = [], ids = new Set()
const log = console.error, fetch = globalThis.fetch
let upstream, calls = 0
const request = async (name, body, status, extra = {}, method = 'POST', signal) => {
  const res = await worker.fetch(new Request(origin + '/__speakly/' + name, {
    method, headers: { ...headers, ...extra }, signal,
    body: typeof body === 'string' ? body : JSON.stringify(body),
  }), env)
  assert.equal(res.status, status)
  const requestId = res.headers.get(id)
  assert.match(requestId, /^[a-f0-9-]{36}$/)
  assert(!ids.has(requestId))
  ids.add(requestId)
  assert.match(res.headers.get('Cache-Control'), /no-store/)
  const text = await res.text()
  assert(!text.includes(privateValue))
  return { res, requestId, data: text && JSON.parse(text) }
}
const failure = async (response, status, reason, payload = input) => {
  upstream = response
  const before = lines.length
  const result = await request('provider', payload, status)
  assert.equal(lines.length, before + 1)
  const entry = lines.at(-1)
  assert.equal(entry.event, 'speakly.error')
  assert(Number.isFinite(Date.parse(entry.time)))
  assert.equal(entry.source, 'server')
  assert.equal(entry.transport, 'relay')
  assert.equal(entry.requestId, result.requestId)
  assert.equal(entry.status, status)
  assert.equal(entry.reason, reason)
  assert(Number.isInteger(entry.durationMs) && entry.durationMs >= 0)
  return result
}
try {
  console.error = (...args) => {
    assert.equal(args.length, 1)
    assert.doesNotMatch(args[0], /do-not-output-this|192\.0\.2|server-gemini|server-groq|https:|stack|Bearer/)
    lines.push(JSON.parse(args[0]))
  }
  globalThis.fetch = async () => { calls++; return upstream() }

  assert.equal((await request('config', undefined, 200)).data.gemini, 1)
  assert.equal((await request('progress', undefined, 200, { 'x-speakly': 'progress' }, 'GET')).data.status, 'disabled')
  const stopped = AbortSignal.abort()
  await request('provider', input, 499, {}, 'POST', stopped)
  assert.equal(lines.length, 0)
  assert.equal(calls, 0)

  const region = await failure(() => Response.json({
    error: { status: 'FAILED_PRECONDITION', message: 'User location is not supported for the API use. ' + privateValue },
  }, { status: 400 }), 400, 'region')
  assert.equal(region.data.error.reason, 'region')
  assert.equal(lines.at(-1).model, input.data.model)
  const model = 'gemini-3.5-flash-lite'
  const generation = { ...input, url: google + 'models/' + model + ':generateContent',
    data: { contents: [{ parts: [{ text: privateValue }] }] } }
  const quota = await failure(() => Response.json({ error: { message: privateValue,
    details: [{ retryDelay: '25s' }, { violations: [{ quotaDimensions: { model } }] }] } },
    { status: 429, headers: { 'Retry-After': '45' } }), 429, 'rate_limit', generation)
  assert.equal(quota.res.headers.get('Retry-After'), '45')
  assert.equal(quota.data.error.details[0].retryDelay, '25s')
  assert.equal(lines.at(-1).quotaScope, 'model')
  assert.equal(lines.at(-1).model, model)
  await failure(() => Response.json({ error: { message: privateValue } }, { status: 503 }), 503, 'unavailable', {
    slot: 'server-groq-1', url: 'https://api.groq.com/openai/v1/chat/completions',
    data: { model: 'qwen/qwen3.8-27b', messages: [{ role: 'user', content: privateValue }] },
  })
  assert.equal(lines.at(-1).provider, 'groq')
  await failure(() => { throw Error(privateValue, { cause: Error('raw stack') }) }, 502, 'network')
  await failure(() => new Response(null, { status: 302, headers: { Location: privateValue } }), 502, 'redirect')
  await failure(() => new Response('<html>' + privateValue), 502, 'decode')
  assert.equal(lines.at(-1).upstreamStatus, 200)
  await failure(() => Response.json({ key: env.GEMINI_API_KEY_1 }), 502, 'decode')
  await failure(() => new Response(privateValue, { status: 403 }), 403, 'decode')
  const badRequest = await request('provider', { ...input, url: privateValue }, 403)
  assert.equal(lines.at(-1).requestId, badRequest.requestId)
  assert.equal(lines.at(-1).stage, 'request')
  const before = lines.length, beforeCalls = calls
  const event = { code: 'http', transport: 'direct', operation: 'gemini_transcribe', status: 400 }
  for (const invalid of [
    { ...event, message: privateValue }, { ...event, status: privateValue }, { ...event, code: privateValue },
    { ...event, operation: '__proto__' }, { ...event, transport: {} }, '{', [], null,
  ]) await request('error', invalid, 400)
  await request('error', 'a'.repeat(193), 413)
  await request('error', event, 415, { 'Content-Type': 'text/plain' })
  await request('error', event, 403, { 'x-speakly': '' })
  await request('error', event, 403, { origin: 'https://elsewhere.test' })
  await request('error', event, 403, { 'Sec-Fetch-Site': 'cross-site' })
  await request('error', undefined, 403, {}, 'GET')
  await request('error?x=' + privateValue, event, 400)
  assert.equal(lines.length, before)
  const accepted = await request('error', event, 204)
  assert.equal(lines.at(-1).requestId, accepted.requestId)
  assert.equal(lines.at(-1).source, 'client')
  assert.equal(lines.at(-1).transport, 'direct')
  assert.equal(lines.at(-1).status, 400)
  assert.equal(lines.at(-1).model, 'gemini-transcribe-1')
  for (let n = 0; n < 49; n++) await request('error', event, 204)
  await request('error', event, 429)
  assert.equal(calls, beforeCalls)
  upstream = () => Response.json({ text: 'Fixture' })
  const acceptedLines = lines.length
  assert.equal((await request('provider', input, 200)).data.text, 'Fixture')
  assert.equal(lines.length, acceptedLines)
  console.log('Packaged Worker: safe HTTP/relay errors, IDs, retry metadata, client boundary and independent reporting cap passed.')
} finally {
  globalThis.fetch = fetch
  console.error = log
}
