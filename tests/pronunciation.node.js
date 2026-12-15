import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { passages } from '../src/passages.js'
import { hasAudibleSignal, summarizeAlignment } from '../src/pronunciation-quality.js'

test('fixed reading corpus has a precomputed English target for every sentence', () => {
  const targets = JSON.parse(readFileSync(new URL('../src/pronunciation-targets.json', import.meta.url)))
  const lines = passages.flatMap(p => p.lines)
  assert.deepEqual(Object.keys(targets), lines)
  for (const line of lines) {
    assert.equal(targets[line].text, line)
    assert.equal(targets[line].lang, 'en')
    assert.ok(targets[line].words.every(word => word.syllables.length))
  }
})

test('holds silence, low model confidence and missing alignment out of feedback', () => {
  assert.equal(hasAudibleSignal(new Float32Array(16000)), false)
  assert.equal(hasAudibleSignal(new Float32Array(5000).fill(.1)), false)
  assert.equal(hasAudibleSignal(new Float32Array(16000).fill(.1)), true) // energy check alone is not VAD
  const word = { text: 'stop', start: 0, end: 1, prob: .9,
    phones: [{ ipa: 's', prob: .1, start: 0, end: .25 }, { ipa: 't', prob: .8, start: .25, end: .5 }] }
  assert.equal(summarizeAlignment({ prob: .1, words: [word] }), null)
  assert.equal(summarizeAlignment({ prob: .9, completeness: .2, words: [word] }), null)
  assert.equal(summarizeAlignment({ prob: .9, words: [{ ...word, omitted: true }] }), null)
  assert.deepEqual(summarizeAlignment({ prob: .9, words: [word] }), [{
    text: 'stop', status: 'matched', phones: [{ ipa: 's', status: 'unclear' }, { ipa: 't', status: 'matched' }],
  }])
})

test('feedback keeps word order, punctuation, repeated words and conservative sound positions', async () => {
  const { feedbackWords, pronunciationCue } = await import('../src/pronunciation-feedback.js')
  const targets = JSON.parse(readFileSync(new URL('../src/pronunciation-targets.json', import.meta.url)))
  const matched = target => target.words.map(w => ({
    text: w.text, status: 'matched',
    phones: w.syllables.flatMap(s => s.phones.map(p => ({ ipa: p.ipa, status: 'matched' }))),
  }))
  for (const target of Object.values(targets)) {
    const words = feedbackWords(target, matched(target))
    assert.equal(words.map(w => w.text + w.punctuation).join(' '), target.text)
    for (const phone of words.flatMap(w => w.phones)) {
      assert.ok(pronunciationCue(phone.ipa, 'en') && pronunciationCue(phone.ipa, 'vi'), phone.ipa)
    }
  }
  const target = Object.values(targets)[0]
  const words = matched(target)
  words[4].status = 'unclear'
  words[4].phones[0].status = 'practice'
  words[7].status = 'practice' // no evidence for a specific sound
  words[9].phones[4].status = 'practice' // word-level match masks the final /t/
  words[10].phones[1].status = 'unclear'
  const view = feedbackWords(target, words)
  assert.deepEqual(view[4].practice, [])
  assert.equal(view[4].phones[0].status, 'unclear')
  assert.equal(view[8].status, 'matched')
  assert.equal(view[7].status, 'practice')
  assert.deepEqual(view[7].practice, [])
  assert.deepEqual(view[9].practice, [4])
  assert.equal(view[9].status, 'practice')
  assert.equal(view[10].status, 'unclear')
  assert.equal(feedbackWords(target, words.slice(1)), null)
  assert.equal(feedbackWords(target, words.reverse()), null)
})

test('streamed chunks count bytes once, repair stale cache and verify before caching', async t => {
  const { loadModelFiles } = await import('../src/pronunciation-loader.js')
  const { createHash } = await import('node:crypto')
  const base = 'https://local.test/pronunciation/'
  const files = { model: { parts: 2, size: 6, sha: createHash('sha256').update('abcdef').digest('hex') } }
  const entries = new Map([[base + 'model.0', 'xxx']])
  const cache = {
    async match(url) { if (entries.has(url)) return new Response(entries.get(url)) },
    async delete(url) { entries.delete(url) },
    async put(url, response) { entries.set(url, await response.text()) },
  }
  const log = [], calls = []
  const load = () => loadModelFiles({ base, files, partSize: 3, cache, onProgress: p => log.push(p) })
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    calls.push(url)
    assert.deepEqual(options, { credentials: 'omit', redirect: 'error', method: 'GET' })
    return new Response(new ReadableStream({
      start(stream) {
        const bytes = Buffer.from(url.endsWith('.0') ? 'abc' : 'def')
        stream.enqueue(bytes.subarray(0, 1))
        stream.enqueue(bytes.subarray(1))
        stream.close()
      },
    }))
  })
  const data = await load()
  assert.equal(Buffer.from(data.model).toString(), 'abcdef')
  assert.deepEqual(calls, [base + 'model.1', base + 'model.0'])
  assert.ok(log.some(p => p.loaded === 4 && p.cached === 3 && p.downloading))
  assert.ok(log.every(p => p.loaded >= p.cached && p.loaded <= p.total))
  assert.equal(log.at(-1).loaded, 6)
  log.length = 0
  await load()
  assert.equal(calls.length, 2)
  assert.ok(log.every(p => p.loaded === p.cached && !p.downloading))
  assert.equal(log.at(-1).cached, 6)
  files.model.sha = 'invalid'
  await assert.rejects(load, /checksum/)
  assert.equal(entries.size, 0)
})

test('an incomplete or oversized model is not accepted', async t => {
  const { loadModelFiles } = await import('../src/pronunciation-loader.js')
  const files = { model: { parts: 1, size: 3, sha: '' } }
  let response
  t.mock.method(globalThis, 'fetch', async () => response)
  const load = () => loadModelFiles({ base: 'https://local.test/', files, partSize: 3, onProgress() {} })
  response = new Response('ab')
  await assert.rejects(load, /Incomplete/)
  response = new Response('abcd')
  await assert.rejects(load, /Oversized/)
  response = new Response('', { status: 503 })
  await assert.rejects(load, /unavailable/)
})

test('Reading warmup waits for load, visibility and paint; only the check sends audio', async t => {
  const { createPronunciationWarmup } = await import('../src/pronunciation-warmup.js')
  const { scorePronunciation } = await import('../src/pronunciation-client.js')
  const workers = [], reports = []
  class FakeWorker {
    constructor() { workers.push(this); this.messages = [] }
    postMessage(message) { this.messages.push(message) }
    send(data) { this.onmessage({ data: { id: this.messages.at(-1).id, ...data } }) }
    terminate() { this.closed = true }
  }
  class OfflineAudioContext {
    decodeAudioData() {
      return { sampleRate: 16000, numberOfChannels: 1, duration: 1,
        getChannelData: () => new Float32Array(16000).fill(.1) }
    }
  }
  let frame, idle
  const document = Object.assign(new EventTarget(), { readyState: 'loading', hidden: true })
  const window = Object.assign(new EventTarget(), {
    navigator: { connection: {} }, Worker: FakeWorker, isSecureContext: true, OfflineAudioContext,
    requestAnimationFrame(fn) { frame = fn }, cancelAnimationFrame() { frame = null },
    requestIdleCallback(fn) { idle = fn }, cancelIdleCallback() { idle = null }, clearTimeout,
  })
  const globals = { window, document, Worker: FakeWorker, location: { protocol: 'https:' } }
  Object.assign(globalThis, globals)
  t.after(() => { for (const key of Object.keys(globals)) delete globalThis[key] })
  t.mock.timers.enable({ apis: ['setTimeout'] })
  const flush = () => new Promise(resolve => setImmediate(resolve))
  const warm = createPronunciationWarmup()
  const cancel = warm.schedule()
  assert.ok(!frame && !idle)
  document.readyState = 'complete'
  window.dispatchEvent(new Event('load'))
  assert.ok(!frame && !idle)
  document.hidden = false
  document.dispatchEvent(new Event('visibilitychange'))
  frame()
  assert.equal(workers.length, 0)
  cancel()
  assert.equal(idle, null)

  const start = () => { warm.schedule(); frame(); return idle() }
  window.navigator.connection.saveData = true
  await start()
  assert.equal(warm.getSnapshot().stage, 'manual')
  assert.equal(workers.length, 0)
  warm.cancel()
  window.navigator.connection.saveData = false
  const loading = start()
  await flush()
  const worker = workers[0]
  assert.deepEqual(Object.keys(worker.messages[0]).sort(), ['id', 'warmup'])
  const progress = { stage: 'model', loaded: 3, total: 10, cached: 2, downloading: true }
  worker.send({ progress })
  assert.deepEqual(warm.getSnapshot(), progress)
  const check = () => scorePronunciation(new Blob(), { words: [] }, new AbortController().signal, p => reports.push(p))
  warm.beforeCheck()
  const scoring = check()
  await flush()
  assert.deepEqual(reports, [progress])
  assert.equal(worker.messages.length, 1)
  worker.send({ progress: { stage: 'engine' } })
  worker.send({ ready: true })
  await loading
  assert.equal(warm.getSnapshot().stage, 'ready')
  assert.equal(reports.at(-1).stage, 'engine')
  assert.equal(workers.length, 1)
  assert.equal(worker.messages[1].samples.length, 16000)
  worker.send({ words: [{ text: 'ok' }] })
  assert.equal((await scoring).status, 'scored')
  t.mock.timers.tick(45_001)
  assert.equal(worker.closed, true)
  assert.equal(workers.length, 1)

  // A route exit cancels cold setup, a stale event is ignored, and a failed
  // replacement setup stays quiet while leaving a fresh explicit retry.
  cancel()
  const interrupted = start()
  await flush()
  const stale = workers.at(-1)
  warm.cancel()
  await interrupted
  stale.send({ ready: true })
  assert.equal(stale.closed, true)
  assert.equal(warm.getSnapshot().stage, 'manual')
  const failed = start()
  await flush()
  workers.at(-1).send({ error: true })
  await failed
  assert.equal(warm.getSnapshot().stage, 'manual')
  assert.equal(workers.at(-1).closed, true)
  const retry = check()
  await flush()
  workers.at(-1).send({ words: [{ text: 'ok' }] })
  assert.equal((await retry).status, 'scored')
  t.mock.timers.tick(45_001)
})
