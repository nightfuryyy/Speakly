import assert from 'node:assert/strict'
import { test } from 'node:test'
import { compatibleEndpoint, compatibleKeyMatches, compatibleRequest } from '../src/compatible.js'
const config = {provider:'compatible',confirmed:true,key:'fixture-only',compatibleURL:'https://api.example.org/v1',compatibleModel:'demo/text'}
test('compatible validates explicit browser-safe endpoints and prohibits OpenAI credentials', async () => {
  for (const url of ['http://example.org','https://localhost','https://192.168.1.5','https://a.local','https://user:pass@example.org','https://example.org/#secret','https://example.org/?secret','https://api.openai.com/v1','https://foo.openai.azure.com/openai']) assert.equal(compatibleEndpoint(url),null)
  assert.equal(compatibleEndpoint(config.compatibleURL),'https://api.example.org/v1/chat/completions')
})
test('compatible uses bearer direct, text-only, no credential forwarding or fallback', async t => {
  const fetch = t.mock.method(globalThis,'fetch',async (url,opts) => {
    assert.equal(url,'https://api.example.org/v1/chat/completions')
    assert.equal(opts.credentials,'omit')
    assert.equal(opts.redirect,'error')
    assert.equal(opts.headers.Authorization,'Bearer fixture-only')
    assert.deepEqual(JSON.parse(opts.body),{model:'demo/text',messages:[{role:'user',content:'hello'}]})
    return new Response('{}',{status:429})
  })
  await assert.rejects(compatibleRequest(config,'hello'), e=>e.cause.status===429)
  await assert.rejects(compatibleRequest({...config,confirmed:false},'hello'))
  await assert.rejects(compatibleRequest(config,'hello',AbortSignal.abort()),{name:'AbortError'})
  assert.equal(fetch.mock.callCount(),1)
})
test('rejects official OpenAI secrets and recognizable cross-provider keys before sending', async t => {
  const mocked = t.mock.method(globalThis, 'fetch', async () => { throw new Error('Never send') })
  for (const key of ['sk-proj-fixture','sk-admin-fixture','sk-svcacct-fixture','sk-or-fixture','gsk_fixture', 'AIza' + 'X'.repeat(35),
    'AQ.' + 'X'.repeat(36), 'sk-' + 'Z'.repeat(20) + 'T3BlbkFJ' + 'Z'.repeat(20)])
    await assert.rejects(compatibleRequest({...config,key}, 'hello'))
  assert.equal(mocked.mock.callCount(), 0)
  assert.equal(compatibleKeyMatches('https://generativelanguage.googleapis.com/v1beta/openai/chat/completions', 'AIzaFixture'), true)
  assert.equal(compatibleKeyMatches('https://api.deepseek.com/chat/completions', 'sk-example-vendor-key'), true)
})
test('rejects echoed exact keys and invalid JSON without propagating response fragments', async t => {
  let result
  t.mock.method(globalThis, 'fetch', async () => result)
  result = new Response('key-fragment malformed')
  await assert.rejects(compatibleRequest(config,'hello'), {message:'API không trả về nội dung văn bản.'})
  for (const content of ['Echo fixture-only', '{"tip":"fixture-\\u006fnly"}']) {
    result = Response.json({choices:[{message:{content}}]})
    await assert.rejects(compatibleRequest(config,'hello'), {message:'API không trả về nội dung văn bản.'})
  }
})
