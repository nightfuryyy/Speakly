import assert from 'node:assert/strict'
import { test } from 'node:test'
import { installErrorReports, reportError } from '../src/clientErrors.js'
import { transcribe } from '../src/transcription.js'
import { analyze } from '../src/coach.js'
import { models } from '../src/gemini.js'
import { record } from '../src/audio.js'
import { startTrace, finishTrace, providerTrace, providerFailure, validProviderBody } from '../worker/errors.js'

const fixture = 'private-fixture-not-for-log'

test('client sends only bounded codes; no exception fields, private content, cancellation or reporting loop', async t => {
  const handlers = {}, posts = []
  globalThis.window = { location: new URL('https://test.chatgpt.site/?' + fixture),
    addEventListener: (name, fn) => { handlers[name] = fn } }
  globalThis.document = { permissionsPolicy: { allowsFeature: () => false } }
  t.after(() => { delete globalThis.window; delete globalThis.document })
  let upstream
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    if (url !== '/__speakly/error') return upstream(url, options)
    posts.push({ url, options })
    throw Error(fixture)
  })
  installErrorReports()
  const poisoned = new Proxy({}, { get() { throw Error('must not inspect events') } })
  handlers.error(poisoned)
  handlers.unhandledrejection(poisoned)
  handlers.error(poisoned)
  reportError(fixture)
  reportError('http', fixture, 'direct', 404)
  reportError('exception', 'app', 'browser', fixture)
  assert.equal(posts.length, 2)

  const settings = { provider: 'gemini', key: 'AQ.' + fixture, confirmed: true, model: models[0] }
  const audio = new Blob([fixture])
  upstream = () => Response.json({ error: { message: fixture } }, { status: 400 })
  await assert.rejects(transcribe(settings, audio))
  assert.deepEqual(JSON.parse(posts.at(-1).options.body),
    { code: 'http', operation: 'gemini_transcribe', transport: 'direct', status: 400 })

  const managed = { ...settings, key: 'server-gemini-1' }
  upstream = () => Response.json({}, { status: 400, headers: { 'X-Speakly-Request-Id': fixture } })
  await assert.rejects(transcribe(managed, audio))
  assert.equal(posts.length, 3) // Already reported on the server.
  upstream = () => { throw Error(fixture) }
  await assert.rejects(transcribe(managed, audio))
  assert.deepEqual(JSON.parse(posts.at(-1).options.body),
    { code: 'network', operation: 'gemini_transcribe', transport: 'relay' })
  const controller = new AbortController()
  upstream = () => { controller.abort(); throw controller.signal.reason }
  await assert.rejects(transcribe(settings, audio, controller.signal))
  assert.equal(posts.length, 4)

  upstream = () => Response.json({ candidates: [{ content: { parts: [{ text: fixture }] } }] })
  await assert.rejects(analyze({ settings, topic: { level: 'B1' }, text: fixture, signal: new AbortController() }))
  assert.equal(JSON.parse(posts.at(-1).options.body).operation, 'feedback')
  await assert.rejects(record(new AbortController().signal))
  assert.equal(JSON.parse(posts.at(-1).options.body).operation, 'microphone')
  assert.equal(posts.length, 6)

  window.speaklyAudio = {}
  reportError('decode', 'audio')
  delete window.speaklyAudio
  for (const address of ['file:///local', 'https://example.com/', 'http://127.0.0.1:4174/', 'http://test.chatgpt.site/']) {
    window.location = new URL(address)
    reportError('decode', 'audio')
  }
  assert.equal(posts.length, 6)
  window.location = new URL('http://127.0.0.1:4184')
  for (let status = 400; status <= 599; status++) reportError('http', 'gemini_models', 'direct', status)
  assert.equal(posts.length, 8)
  for (const { options } of posts) {
    assert.equal(options.credentials, 'omit')
    assert.equal(options.redirect, 'error')
    assert.equal(options.mode, 'same-origin')
    assert.equal(options.referrer, '')
    assert.equal(options.referrerPolicy, 'strict-origin')
    assert.ok(options.body.length < 192)
    assert.deepEqual(options.headers, { 'Content-Type': 'application/json', 'x-speakly': 'personal' })
  }
  assert.equal(JSON.stringify(posts).includes(fixture), false)
})

test('private relay errors use server IDs and recognized codes only, not provider-supplied strings', async t => {
  const lines = []
  t.mock.method(console, 'error', (...args) => lines.push(args))
  const trace = startTrace('provider')
  providerTrace(trace, 'https://generativelanguage.googleapis.com/v1beta/interactions', 'gemini-transcribe-1')
  const failure = await providerFailure(trace, Response.json({
    error: { message: 'User location is not supported for the API use. ' + fixture,
      reason: fixture, details: [{ retryDelay: [fixture] }] },
  }, { status: 400 }))
  finishTrace(trace, 400)
  assert.equal(lines.length, 1)
  assert.equal(lines[0].length, 1)
  const error = JSON.parse(lines[0][0])
  assert.equal(error.requestId, trace.requestId)
  assert.equal(error.source, 'server')
  assert.equal(error.transport, 'relay')
  assert.equal(error.operation, 'gemini_transcribe')
  assert.equal(error.reason, 'region')
  assert.equal(failure.error.reason, 'region')
  assert.equal(JSON.stringify([failure, lines]).includes(fixture), false)
})

test('relay response validation checks binary WAV offsets in Worker and Node', () => {
  const wav = Buffer.alloc(0x80c4 + 8)
  wav.write('RIFF')
  wav.writeUInt32LE(wav.length - 8, 4) // C4 80 decodes to a single UTF-8 character.
  wav.write('WAVE', 8)
  assert(validProviderBody(wav, fixture, true))
  assert(validProviderBody(wav.buffer, fixture, true))
  wav.write('FAIL', 8)
  assert(!validProviderBody(wav, fixture, true))
})
