import assert from 'node:assert/strict'
import { setImmediate } from 'node:timers/promises'
import { test } from 'node:test'
import { wav } from '../src/audio.js'
import { models } from '../src/gemini.js'
import { clearPools, resetKeyOrder } from '../src/quota.js'
import { canRetryRecording, recordingMessage, recordingPreference, reviewRecording } from '../src/recordingRetry.js'
import { uiText } from '../src/uiLanguage.js'

const settings = {
  provider: 'gemini', model: models[0], confirmed: true,
  key: 'server-gemini-1', spares: ['server-gemini-2'], geminiSeparate: true,
  groqConfirmed: true, groq: ['server-groq-1', 'server-groq-2'], groqSeparate: true,
  groqRecordingFallback: true,
}
const blob = wav([[0, 0.5, -0.5, 0.25]], 16000)
const reference = wav([[-0.75, 0.1, 0.9]], 16000)
const base64 = async blob => Buffer.from(await blob.arrayBuffer()).toString('base64')
const bad = (status, error = {}, headers = {}) => Response.json({ error }, { status, headers })
const region = () => bad(400, { reason: 'region' })
const recognized = () => Response.json({ output_text: 'Tea please.' })
const whispered = () => Response.json({ text: 'Tea please.' })
const reply = { usage: 'OK', pronunciation: 'only if audio', focus: 'tea' }
const groq = () => Response.json({ choices: [{ message: { content: JSON.stringify(reply) } }] })
const gemini = () => Response.json({ candidates: [{ content: { parts: [{ text: JSON.stringify(reply) }] } }] })
const id = '77343381-495d-41d4-9871-59d9453a4430'

function harness(t, handlers) {
  clearPools()
  t.mock.timers.enable({ apis: ['Date', 'setTimeout'], now: Date.UTC(2026, 0, 1) })
  const sent = [], progress = [], heard = []
  const old = globalThis.FileReader
  globalThis.FileReader = class {
    async readAsDataURL(value) {
      this.result = 'data:audio/wav;base64,' + await base64(value)
      this.onload()
    }
  }
  t.after(() => {
    if (old) globalThis.FileReader = old
    else delete globalThis.FileReader
    clearPools()
  })
  t.mock.method(globalThis, 'fetch', async (path, opts) => {
    assert.equal(path, '/__speakly/provider')
    const item = JSON.parse(opts.body)
    sent.push({ ...item, at: Date.now(), signal: opts.signal })
    return handlers[sent.length - 1](item)
  })
  const ctrl = new AbortController()
  return {
    ctrl, sent, progress, heard,
    slots: () => sent.map(r => r.slot),
    run: (args = {}) => reviewRecording({
      settings, blob, reference, signal: ctrl.signal, topic: { level: 'A1' }, target: 'Tea please.',
      onTranscript: r => heard.push(r), onProgress: msg => progress.push(msg), ...args,
    }),
    tick: async ms => {
      t.mock.timers.tick(ms)
      await setImmediate()
    },
  }
}

test('a previous opt-out migrates to off; invalid configuration or missing audio never sends', async t => {
  const h = harness(t, [])
  assert.equal(recordingPreference(), false)
  assert.equal(canRetryRecording(settings), true)
  for (const change of [
    { provider: 'router' }, { key: '' }, { confirmed: false }, { groqConfirmed: false }, { groq: [] },
    { groqRecordingFallback: false }, { groqRecorded: true }, { model: 'unapproved' }, { available: [] },
  ]) {
    await assert.rejects(h.run({ settings: { ...settings, ...change } }))
  }
  for (const empty of [null, new Blob([]), new Blob(['not a recording']),
    new Blob([new Uint8Array(100)], { type: 'audio/wav' })])
    await assert.rejects(h.run({ blob: empty }))
  assert.equal(h.sent.length, 0)
})

test('Gemini success stops; region refusal → Whisper for learner only → Qwen without pronunciation', async t => {
  const h = harness(t, [recognized, gemini, region, whispered, groq])
  const first = await h.run()
  assert.equal(first.provider, 'Gemini')
  assert.equal(first.pronunciation, reply.pronunciation)
  assert.equal(h.sent.length, 2)
  assert.equal(h.sent[1].data.contents[0].parts.filter(p => p.inlineData).length, 2)
  const result = await h.run()
  assert.equal(result.provider, 'Groq')
  assert.equal(result.pronunciation, '')
  assert.equal(result.focus, '')
  assert.equal(h.sent.length, 5)
  assert.equal(h.sent[3].data.wav, await base64(blob))
  assert.ok(!JSON.stringify(h.sent[3]).includes(await base64(reference)))
  assert.match(h.sent[4].data.messages[0].content, /Tea please/)
  assert.doesNotMatch(JSON.stringify(h.sent[4]), /inlineData|audio\/wav|Listen independently/)
})

test('Gemini → Groq → wait >=5 s → Groq → last Gemini; no rotation, feedback uses the same WAV', async t => {
  const h = harness(t, [region, () => bad(503), () => bad(502), recognized, gemini])
  const result = h.run()
  await setImmediate()
  assert.deepEqual(h.slots(), [settings.key, settings.groq[0]])
  assert.equal(h.progress.at(-1).seconds, 5)
  await h.tick(4999)
  assert.equal(h.sent.length, 2)
  await h.tick(1)
  assert.equal((await result).provider, 'Gemini')
  assert.deepEqual(h.slots(), [settings.key, settings.groq[0], settings.groq[0], settings.key, settings.key])
  assert.equal(h.sent[2].at - h.sent[1].at, 5000)
  assert.deepEqual(h.sent[1].data, h.sent[2].data)
  assert.deepEqual(h.sent[0].data, h.sent[3].data)
  assert.equal(h.heard.length, 1)
})

test('a completed transcript is reused for both Groq attempts and final Gemini; no duplicate WAV', async t => {
  const h = harness(t, [recognized, () => bad(503), () => bad(500), () => bad(502), gemini])
  const result = h.run()
  await setImmediate()
  assert.equal(h.heard.length, 1)
  await h.tick(5000)
  const outcome = await result
  assert.equal(outcome.provider, 'Gemini')
  assert.equal(outcome.textOnly, true)
  assert.equal(outcome.pronunciation, '')
  assert.deepEqual(h.slots(), [settings.key, settings.key, settings.groq[0], settings.groq[0], settings.key])
  assert.equal(h.heard.length, 1)
  for (const item of h.sent.slice(2)) {
    assert.match(JSON.stringify(item.data), /Tea please/)
    assert.doesNotMatch(JSON.stringify(item.data), /inlineData|audio\/wav|Listen independently/)
  }
})

test('Qwen retry after Whisper succeeds never re-uploads the recording', async t => {
  const h = harness(t, [region, whispered, () => bad(503), groq])
  const result = h.run()
  await setImmediate()
  await h.tick(5000)
  assert.equal((await result).provider, 'Groq')
  assert.equal(h.sent.filter(x => x.url.includes('/audio/transcriptions')).length, 1)
  assert.equal(h.sent.filter(x => x.url.includes('/chat/completions')).length, 2)
})

test('429 and Retry-After lengthen each provider wait; a last failure stops with a safe reference', async t => {
  const h = harness(t, [
    () => bad(429, { quotaScope: 'global' }, { 'Retry-After': '20' }),
    () => bad(429, { details: [{ retryDelay: '8.2s' }] }, { 'Retry-After': '7' }),
    () => bad(503),
    () => bad(502, { message: 'private provider body' }, { 'X-Speakly-Request-Id': id }),
  ])
  const result = assert.rejects(h.run(), error => {
    const message = recordingMessage((s, v) => uiText('vi', s, v), error.cause)
    assert.match(message, /Gemini.*HTTP 502/)
    assert.ok(message.includes(id))
    assert.doesNotMatch(JSON.stringify(error.cause) + message, /private|server-gemini|server-groq|Tea please/)
    return true
  })
  await setImmediate()
  assert.equal(h.progress.at(-1).seconds, 9)
  await h.tick(8999)
  assert.equal(h.sent.length, 2)
  await h.tick(1)
  assert.equal(h.sent.length, 3)
  assert.equal(h.progress.at(-1).seconds, 11)
  await h.tick(10_999)
  assert.equal(h.sent.length, 3)
  await h.tick(1)
  await result
  await h.tick(120_000)
  assert.deepEqual(h.slots(), [settings.key, settings.groq[0], settings.groq[0], settings.key])
})

test('429 without hints defaults to 60s; long cooldown stops instead of queueing a later upload', async t => {
  const h = harness(t, [region, () => bad(429), whispered, groq, region, () => bad(429, {}, { 'Retry-After': '600' })])
  const result = h.run()
  await setImmediate()
  await h.tick(59_999)
  assert.equal(h.sent.length, 2)
  await h.tick(1)
  assert.equal((await result).provider, 'Groq')
  await assert.rejects(h.run(), e => e.cause.provider === 'Groq' && e.cause.retryAt - Date.now() === 600_000)
  await h.tick(700_000)
  assert.equal(h.sent.length, 6)
})

test('shared relay 429 never switches or rotates, even after a settings change', async t => {
  const h = harness(t, [() => bad(429, { message: 'Rate limit', quotaScope: 'global' })])
  await assert.rejects(h.run(), e => e.cause.scope === 'relay')
  resetKeyOrder('Gemini')
  resetKeyOrder('Groq')
  await assert.rejects(h.run(), e => e.cause.scope === 'relay')
  assert.deepEqual(h.slots(), [settings.key])
})

test('permissions, billing, invalid input, malformed and empty responses are terminal', async t => {
  const responses = [() => bad(400), () => bad(401), () => bad(402), () => bad(403), () => bad(413),
    () => bad(400, { reason: 'billing' }), () => bad(500, { reason: 'permission' }),
    () => Response.json({ output_text: '  ' }), () => new Response('not json')]
  const h = harness(t, responses)
  for (const [i] of responses.entries()) {
    clearPools()
    await assert.rejects(h.run())
    assert.equal(h.sent.length, i + 1)
  }
})

test('cancellation during sleep prevents any remaining retry or result', async t => {
  const h = harness(t, [region, () => bad(503)])
  const result = assert.rejects(h.run(), { name: 'AbortError' })
  await setImmediate()
  assert.equal(h.progress.at(-1).phase, 'wait')
  h.ctrl.abort()
  await result
  await h.tick(130_000)
  assert.equal(h.sent.length, 2)
  assert.equal(h.heard.length, 0)
})

test('a stale success after cancellation cannot continue, even if the transport ignores abort', async t => {
  const pending = Promise.withResolvers()
  const h = harness(t, [() => pending.promise])
  const result = assert.rejects(h.run(), { name: 'AbortError' })
  await setImmediate()
  h.ctrl.abort()
  await result
  assert.ok(h.sent[0].signal.aborted)
  pending.resolve(recognized())
  await setImmediate()
  assert.equal(h.heard.length, 0)
  assert.equal(h.sent.length, 1)
})

test('provider timeout and transport failures recover, unlike a user cancellation', async t => {
  const pending = Promise.withResolvers()
  const h = harness(t, [() => pending.promise, () => { throw new TypeError('offline') }, whispered, groq])
  const result = h.run()
  await setImmediate()
  await h.tick(50_000)
  assert.equal(h.sent.length, 2)
  assert.ok(h.sent[0].signal.aborted)
  pending.resolve(recognized())
  await h.tick(5000)
  assert.equal((await result).provider, 'Groq')
  assert.equal(h.heard.length, 1)
  assert.equal(h.heard[0].source, 'Groq Whisper Large v3 Turbo')
})

test('invalid transcript text, word values and timestamps never reach the view or feedback', async t => {
  const invalid = [
    { outputs: [{ text: { hello: true } }] },
    { output_text: '\u200b' },
    { steps: [{ content: [{ text: 42 }] }] },
    { steps: [{ content: [{ text: 'Tea', annotations: [{ type: 'word_info', text: {}, start_offset: '0s', end_offset: '1s' }] }] }] },
    { steps: [{ content: [{ text: 'Tea', annotations: [{ type: 'word_info', text: 'tea', start_offset: '0bad', end_offset: '1s' }] }] }] },
  ]
  const invalidGroq = [
    { text: { not: 'text' } }, { text: '\u200b' }, { text: 'Tea', words: {} },
    { text: 'Tea', words: [{ word: {}, start: 0, end: 1 }] },
    { text: 'Tea', words: [{ word: 'Tea', start: 0, end: 'Infinity' }] },
    { text: 'Tea', words: [{ word: 'Tea', start: 1, end: 0 }] },
  ]
  const h = harness(t, [...invalid.map(data => () => Response.json(data)),
    ...invalidGroq.flatMap(data => [region, () => Response.json(data)])])
  for (const data of [...invalid, ...invalidGroq]) {
    const before = h.sent.length
    await assert.rejects(h.run(), error => error.cause.kind === 'schema')
    assert.equal(h.sent.length - before, invalid.includes(data) ? 1 : 2)
    assert.equal(h.heard.length, 0)
  }
})

test('actual relay preserves terminal decode, permission, and billing failures across repeated clicks', async t => {
  const { default: worker } = await import('../worker/index.js')
  const origin = 'https://fixture.example'
  const env = { GEMINI_API_KEY_1: 'AQ.synthetic', GROQ_API_KEY_1: 'gsk_synthetic' }
  let respond
  const calls = []
  t.mock.method(console, 'error', () => {})
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    if (url === '/__speakly/provider')
      return worker.fetch(new Request(origin + url, { ...options, headers: { ...options.headers, Origin: origin } }), env)
    calls.push(url)
    return respond()
  })
  t.after(clearPools)
  for (const [status, reason] of [[502, 'schema'], [429, 'billing'], [503, 'permission']]) {
    clearPools()
    const before = calls.length
    respond = () => reason === 'schema' ? new Response('private garbage', { status: 200 })
      : bad(status, { reason }, { 'Retry-After': '60' })
    for (let click = 0; click < 2; click++)
      await assert.rejects(reviewRecording({
        settings, blob, signal: AbortSignal.timeout(1000), topic: { level: 'A1' },
      }), error => error.cause.status === status && error.cause.kind === reason &&
        !JSON.stringify(error.cause).includes('private garbage'))
    assert.equal(calls.length - before, 1)
    assert.match(calls.at(-1), /googleapis.com\/v1beta\/interactions/)
  }
})
