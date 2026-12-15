import { test } from 'node:test'
import { equal, rejects } from 'node:assert/strict'
import { providerFetch } from '../src/provider.js'
import { nativeKeyValid } from '../src/nativeKey.js'
import { askGuide } from '../src/guide.js'

test('native key formats are disjoint and slots require the matching managed provider', () => {
  const credentials = { gemini: 'AIza_fixture', groq: 'gsk_fixture', router: 'sk-or-v1-fixture' }
  for (const [provider, key] of Object.entries(credentials)) {
    for (const name of Object.keys(credentials)) equal(nativeKeyValid(name, key), provider === name)
    for (const prefix of ['sk-proj-', 'sk-svcacct-', 'sk-admin-', 'sk-'])
      equal(nativeKeyValid(provider, prefix + 'A'.repeat(160)), false)
  }
  equal(nativeKeyValid('gemini', 'AQ.fixture'), true)
  equal(nativeKeyValid('gemini', 'server-gemini-1'), false)
  equal(nativeKeyValid('gemini', 'server-gemini-1', true), true)
  equal(nativeKeyValid('gemini', 'server-groq-1', true), false)
  equal(nativeKeyValid('router', 'server-groq-1', true), false)
})

test('native transport blocks wrong credentials and conflicting auth headers before fetch', async (t) => {
  const fetch = t.mock.method(globalThis, 'fetch', () => { throw Error('unexpected call') })
  for (const [url, headers] of [
    ['https://generativelanguage.googleapis.com/v1beta/models', { 'x-goog-api-key': 'gsk_fixture' }],
    ['https://generativelanguage.googleapis.com/v1beta/models', { 'x-goog-api-key': 'server-groq-1' }],
    ['https://generativelanguage.googleapis.com/v1beta/models', { 'x-goog-api-key': 'AQ.fixture', Authorization: 'Bearer sk-proj-fixture' }],
    ['https://api.groq.com/openai/v1/chat/completions', { Authorization: 'Bearer sk-or-v1-fixture' }],
    ['https://openrouter.ai/api/v1/chat/completions', { Authorization: 'Bearer sk-proj-fixture' }],
    ['https://openrouter.ai/api/v1/chat/completions', { Authorization: 'Bearer sk-or-v1-fixture', 'x-goog-api-key': 'AQ.fixture' }],
  ]) await rejects(providerFetch(url, { headers }), /không đúng định dạng/)
  await rejects(askGuide({ groqConfirmed: true, groq: ['AQ.fixture'] }, {}, 'vi', [], 'Học như thế nào?', new AbortController().signal), /không đúng định dạng/)
  equal(fetch.mock.callCount(), 0)
})
