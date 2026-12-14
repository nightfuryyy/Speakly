import assert from 'node:assert/strict'
import { setImmediate } from 'node:timers/promises'
import { test } from 'node:test'
import { analyze, generateInterviewQuestions } from '../src/coach.js'
import { calls, coachRequest, hydrogen, models, probeModel } from '../src/gemini.js'
import { clearPools, geminiQuotaScope } from '../src/quota.js'

const base = Object.freeze({
  provider: 'gemini',
  model: hydrogen,
  confirmed: true,
  key: 'server-gemini-1',
  spares: ['server-gemini-2', 'server-gemini-3'],
})
const request = (changes = {}, signal) => coachRequest({ ...base, ...changes }, [{ text: 'QA' }], signal)
const error = (status, value = {}, after = '30') =>
  Response.json({ error: value }, { status, headers: { 'Retry-After': after } })
function mock(t, respond) {
  clearPools()
  const requests = []
  t.mock.method(globalThis, 'fetch', (url, opts) => {
    assert.equal(url, '/__speakly/provider')
    assert.equal(opts.credentials, 'same-origin')
    const { slot, data, url: endpoint } = JSON.parse(opts.body)
    assert.match(endpoint, /^https:\/\/generativelanguage.googleapis.com\/v1beta\/models\//)
    const model = endpoint.split('/').at(-1).split(':')[0]
    assert.ok(models.includes(model))
    assert.match(slot, /^server-gemini-[123]$/)
    requests.push({ model, slot, data })
    return respond(requests.length, opts.signal)
  })
  return requests
}

test('503 changes model, never slot, including when independent; counts sends and respects checked subset', async (t) => {
  const before = calls(hydrogen)
  const callsMade = mock(t, (i) => (i === 1 ? error(503) : Response.json({})))
  const config = { available: ['paid-only', hydrogen, models[1]], geminiSeparate: true }
  const { model } = await request(config)
  assert.equal(model, models[1])
  assert.equal(calls(hydrogen), before + 1)
  assert.equal((await request(config)).model, models[1])
  assert.deepEqual(
    callsMade.map((v) => v.model),
    [hydrogen, models[1], models[1]],
  )
  assert.equal(callsMade[0].slot, callsMade[1].slot)
  assert.equal(callsMade[1].data.generationConfig.thinkingConfig, undefined)
  assert.equal(base.model, hydrogen)
})

test('no unapproved model, no fallback on probe, no switch on client/schema errors', async (t) => {
  let status = 503
  const sent = mock(t, () => error(status))
  await assert.rejects(request({ confirmed: false }), /Free Tier/)
  await assert.rejects(request({ model: 'paid-only' }), /Free Tier/)
  await assert.rejects(request({ available: [] }), /Không tìm/)
  assert.equal(sent.length, 0)
  await assert.rejects(probeModel(base), /Model/)
  await assert.rejects(request({ available: [hydrogen, 'paid-only'] }), /503/)
  clearPools()
  for (status of [400, 402, 403, 404]) assert.equal((await request()).response.status, status)
  assert.equal(sent.length, 6)
  assert.ok(sent.every((r) => r.model === hydrogen))
})

test('429 is model-specific only when every violation is scoped to that model', () => {
  const scoped = { quotaDimensions: { model: hydrogen } }
  const scope = (...violations) =>
    geminiQuotaScope(
      {
        error: {
          message: 'Please check your plan and billing details.',
          details: [{ violations }],
        },
      },
      hydrogen,
    )
  assert.equal(scope(scoped), 'model')
  assert.equal(scope({ quotaDimensions: { model: models[0] } }), 'project')
  assert.equal(scope(scoped, {}), 'project')
  assert.equal(scope(), 'project')
  assert.equal(scope({ ...scoped, quotaId: 'RequestsPerAccount' }), 'global')
})

test('429 via relay retries the same slot on a different model only with sanitized model scope', async (t) => {
  const sent = mock(t, (i) => (i === 1 ? error(429, { quotaScope: 'model' }) : Response.json({})))
  assert.equal((await request()).model, models[0])
  assert.deepEqual(
    sent.map((v) => v.slot),
    [base.key, base.key],
  )
})

test('unknown/project/worker 429 holds the group through longest Retry-After; no cross-model retry', async (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: Date.UTC(2026, 1, 1) })
  let issue
  const sent = mock(t, () => error(429, issue, new Date(Date.now() + 30_000).toUTCString()))
  for (issue of [{}, { quotaScope: 'project' }, { quotaScope: 'global' }, { message: 'Rate limit' }]) {
    clearPools()
    const prior = sent.length
    const geminiSeparate = issue.quotaScope === 'global' || issue.message === 'Rate limit'
    issue.details = [{ retryDelay: '36.4s' }]
    await assert.rejects(request({ geminiSeparate }), /37 giây/)
    t.mock.timers.tick(35_000)
    await assert.rejects(request({ model: models[0], geminiSeparate }), /Hãy chờ thêm 2 giây/)
    assert.equal(sent.length, prior + 1)
    t.mock.timers.tick(2000)
    await assert.rejects(request({ geminiSeparate }), /37 giây/)
    assert.equal(sent.length, prior + 2)
  }
})

test('independent project pool rotates once on 429; subsequent 503 cannot trigger a third send', async (t) => {
  const sent = mock(t, (i) => (i === 1 ? error(429, { quotaScope: 'project' }) : error(503)))
  await assert.rejects(request({ geminiSeparate: true }), /503/)
  assert.deepEqual(
    sent.map((v) => v.model),
    [hydrogen, hydrogen],
  )
  assert.deepEqual(
    sent.map((v) => v.slot),
    [base.key, base.spares[0]],
  )
})

test('aborting during backoff cannot send a recording or a second request', async (t) => {
  const controller = new AbortController()
  const sent = mock(t, () => error(503))
  const work = request({}, controller.signal)
  await setImmediate()
  controller.abort()
  await assert.rejects(work, { name: 'AbortError' })
  assert.equal(sent.length, 1)
  await assert.rejects(request({}, controller.signal), { name: 'AbortError' })
  assert.equal(sent.length, 1)
})

test('interview failover is bound by the original 45s timeout, not another 45s per model', async (t) => {
  t.mock.timers.enable({ apis: ['Date', 'setTimeout'] })
  const sent = mock(t, (i, signal) => {
    if (i === 1) return new Promise((resolve) => setTimeout(() => resolve(error(503)), 44_900))
    return new Promise((_, reject) => signal.addEventListener('abort', () => reject(signal.reason)))
  })
  const work = generateInterviewQuestions(base, { role: 'QA' }, 3, new AbortController())
  t.mock.timers.tick(44_900)
  await setImmediate()
  const result = assert.rejects(work, /hết thời gian chờ/)
  t.mock.timers.tick(100)
  await result
  assert.equal(sent.length, 1)
})

test('only usable text feedback counts, never the transcript, hidden thoughts or unrelated metadata', async (t) => {
  let value
  const sent = mock(t, () =>
    Response.json({
      candidates: [
        {
          content: {
            parts: [
              { thought: true, text: '{"usage":"not feedback"}' },
              { text: JSON.stringify(value) },
            ],
          },
        },
      ],
    }),
  )
  const run = () =>
    analyze({
      settings: base,
      text: 'My answer',
      topic: { level: 'B1' },
      question: 'Question?',
      signal: new AbortController(),
    })
  for (value of [
    null,
    {},
    [{ usage: 'not an object' }],
    {
      usage: '   ',
      suggestion: 9,
      content: 'wrong mode',
      pronunciation: 'no audio',
      focus: 'no',
      hint: 'orphan',
    },
  ]) {
    await assert.rejects(run(), /định dạng/)
  }
  value = { usage: null, suggestion: ' A better sentence. ', reply: 'Next?' }
  const result = await run()
  assert.equal(result.usage, '')
  assert.equal(result.suggestion, 'A better sentence.')
  assert.equal(result.transcript, 'My answer')
  assert.equal(result.reply, 'Next?')
  assert.equal(sent.length, 5)
})
