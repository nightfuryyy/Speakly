import assert from 'node:assert/strict'
import { test } from 'node:test'
import { analyze, generateInterviewQuestions } from '../src/coach.js'
import { geminiRequest, groqCoachModel, hydrogen, models, probeModel } from '../src/gemini.js'
import { askGuide, buildGuideMessages, guideAdvice } from '../src/guide.js'
import { clearPools, resetKeyOrder } from '../src/quota.js'

const base = {
  provider: 'gemini', model: hydrogen, confirmed: true,
  key: 'server-gemini-1', spares: ['server-gemini-2'],
  groqConfirmed: true, groq: ['server-groq-1', 'server-groq-2'],
}
const failure = (status, error = {}) =>
  Response.json({ error }, { status, headers: { 'Retry-After': '120' } })
const groq = (value = { usage: 'Correct usage.' }) =>
  Response.json({ choices: [{ message: { content: JSON.stringify(value) } }] })
const feedback = (settings = base, input = {}) => analyze({
  settings, question: 'What would you like?', text: 'I would like some tea.',
  topic: { level: 'B1' }, signal: new AbortController(), ...input,
})
function transport(t, respond) {
  clearPools()
  const sent = []
  t.mock.method(globalThis, 'fetch', (url, opts) => {
    assert.equal(url, '/__speakly/provider')
    const request = JSON.parse(opts.body)
    sent.push(request)
    return respond(request, sent.length)
  })
  return sent
}
const slots = (sent) => sent.map(({ slot }) => slot)

test('project 429 uses Groq text; probes and captions honor the same longest cooldown', async (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: Date.UTC(2026, 1, 1) })
  const sent = transport(t, ({ slot }, n) =>
    n === 1 ? failure(429, { quotaScope: 'project', details: [{ retryDelay: '125s' }] })
    : slot.includes('groq') ? groq({ usage: 'Good!', pronunciation: 'not allowed' })
    : Response.json({ candidates: [{ content: { parts: [{ text: 'Hello' }] } }] }))
  const result = await feedback()
  assert.equal(result.model, groqCoachModel)
  assert.equal(result.provider, 'Groq')
  assert.equal(result.pronunciation, '')
  assert.equal(sent[1].url, 'https://api.groq.com/openai/v1/chat/completions')
  assert.equal(sent[1].data.messages.length, 1)
  assert.match(sent[1].data.messages[0].content, /I would like some tea/)
  assert.deepEqual(sent[1].data.response_format, { type: 'json_object' })
  t.mock.timers.tick(121_000)
  resetKeyOrder('Gemini')
  await assert.rejects(probeModel(base), /4 giây/)
  await assert.rejects(geminiRequest({ ...base, model: models[0] }, { contents: [] }), /4 giây/)
  await feedback()
  assert.deepEqual(slots(sent), ['server-gemini-1', 'server-groq-1', 'server-groq-2'])
  t.mock.timers.tick(4000)
  await probeModel(base)
  assert.equal(sent[3].slot, base.key)
})

test('a probe 429 blocks other generation routes; no Groq if disabled or unconfirmed', async (t) => {
  const sent = transport(t, () => failure(429))
  await assert.rejects(probeModel(base), /120 giây/)
  for (const change of [{ groqFallback: false }, { groqConfirmed: false }, { groq: [] }])
    await assert.rejects(feedback({ ...base, ...change, model: models[0] }), /Hãy chờ/)
  assert.deepEqual(slots(sent), [base.key])
})

test('relay throttling stops both providers across settings changes', async (t) => {
  const sent = transport(t, () => failure(429, { message: 'Rate limit', quotaScope: 'global' }))
  const config = { ...base, geminiSeparate: true, groqSeparate: true }
  await assert.rejects(feedback(config), /120 giây/)
  for (const provider of ['Gemini', 'Groq']) resetKeyOrder(provider)
  await assert.rejects(feedback(config), /Hãy chờ/)
  await assert.rejects(askGuide(config, {}, 'vi', [], 'Học sao?', new AbortController().signal), /Hãy chờ/)
  assert.equal(sent.length, 1)
})

test('two independent Gemini projects with 429 then Groq; capped even if Groq orgs are independent', async (t) => {
  const sent = transport(t, () => failure(429, { quotaScope: 'project' }))
  await assert.rejects(feedback({ ...base, geminiSeparate: true, groqSeparate: true }), /Groq/)
  assert.deepEqual(slots(sent), [base.key, base.spares[0], base.groq[0]])
})

test('an independent Groq organization may recover after the single shared Gemini pool 429', async (t) => {
  const sent = transport(t, (_, n) => n < 3 ? failure(429) : groq())
  const result = await feedback({ ...base, groqSeparate: true })
  assert.equal(result.usage, 'Correct usage.')
  assert.deepEqual(slots(sent), [base.key, ...base.groq])
})

test('503 tries another listed Gemini model before Groq; questions are validated and attributed', async (t) => {
  const questions = Array.from({ length: 6 }, (_, i) => ({ en: 'Question ' + i, vi: 'Dịch', tip: 'Tip' }))
  const sent = transport(t, (_, n) => n < 3 ? failure(503) : groq({ questions }))
  const result = await generateInterviewQuestions(base, { role: 'QA' }, 6, new AbortController())
  assert.equal(result.provider, 'Groq')
  assert.deepEqual(result.questions, questions)
  assert.deepEqual(slots(sent), [base.key, base.key, base.groq[0]])
  assert.ok(sent[0].url.includes(hydrogen) && sent[1].url.includes(models[0]))
  assert.match(sent[2].data.messages[0].content, /exactly 6.*questions/)
  await assert.rejects(generateInterviewQuestions(base, { role: 'QA' }, 3,
    new AbortController()), /chưa phù hợp/)
})

test('only one Gemini model available: 503 can fall back; empty and hidden-only feedback is rejected', async (t) => {
  const sent = transport(t, (_, n) => n === 1 ? failure(503) : groq({ meaning: '\u200b', usage: '' }))
  await assert.rejects(feedback({ ...base, available: [hydrogen] }), /định dạng/)
  assert.deepEqual(slots(sent), [base.key, base.groq[0]])
})

test('no cross-provider recovery for permissions, bad requests or invalid replies', async (t) => {
  let response
  const sent = transport(t, () => response)
  for (response of [
    failure(400), failure(402), failure(403), failure(404),
    Response.json({ candidates: [] }),
  ]) {
    clearPools()
    await assert.rejects(feedback())
  }
  assert.deepEqual(slots(sent), Array(5).fill(base.key))
})

test('explicit speaking controls get instructions, not exercises; English study questions get exercises', () => {
  for (const [question, lang, expected] of [
    ['Làm sao để lưu câu trong Luyện nói?', 'vi', /Lưu câu.*Đã lưu.*Ôn câu đã lưu/],
    ['How do I record in Speaking?', 'en', /Record.*Stop recording.*Listen back/],
    ['How do I save a sentence in Speaking?', 'en', /Save sentence.*Review saved sentences/],
    ['Lam sao de ghi am trong Luyen noi?', 'vi', /Ghi âm.*Dừng ghi âm.*Nghe lại/],
  ]) {
    assert.match(guideAdvice(question, 5, {}, lang), expected)
    assert.match(buildGuideMessages({ question, language: lang })[0].content, expected)
  }
  const question = 'Tôi muốn tự học tiếng Anh, nên bắt đầu ở đâu?'
  assert.match(guideAdvice(question, 5, {}), /^Cần AI để trả lời câu này/)
  assert.match(guideAdvice(question, 5, {}, 'vi', { providerFailed: true }), /Bài tập/)
  assert.doesNotMatch(buildGuideMessages({ question })[0].content, /Bối cảnh phỏng vấn/)
})


test('Gemini account limit stops Gemini key and model retries, but not Groq', async (t) => {
  const sent = transport(t, (_, n) =>
    n === 1 ? failure(429, { quotaScope: 'global', message: 'Provider request failed' }) : groq())
  const config = { ...base, geminiSeparate: true }
  assert.equal((await feedback(config)).provider, 'Groq')
  await assert.rejects(probeModel({ ...config, model: models[0] }), /Hãy chờ/)
  assert.deepEqual(slots(sent), [base.key, base.groq[0]])
})

test('a Groq outage after a regional refusal cannot retry Gemini', async t => {
  const sent = transport(t, (_, n) => n === 1 ? failure(400, { reason: 'region' }) : failure(503))
  await assert.rejects(feedback(), /Groq/)
  assert.deepEqual(slots(sent), [base.key, base.groq[0]])
})
