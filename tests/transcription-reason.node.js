import assert from 'node:assert/strict'
import test from 'node:test'
import { transcriptionReason } from '../src/transcription.js'

test('Gemini geography requires an explicit restriction, never a region mention alone', () => {
  const get = error => transcriptionReason({ error })
  assert.equal(get({ code: 'failed_precondition', message: 'User location is not supported for the API use.' }), 'region')
  assert.equal(get({ reason: 'region' }), 'region')
  assert.equal(get({ details: [{ reason: 'USER_LOCATION_NOT_SUPPORTED' }] }), 'region')
  assert.equal(get({ message: 'The service is not available in your country.' }), 'region')
  assert.equal(get({ message: 'Gemini API free tier is not available in your country. Enable billing.' }), 'billing')
  assert.equal(get({ code: 'failed_precondition', message: 'Billing is required.' }), 'billing')
  assert.equal(get({ code: 'failed_precondition', message: 'Try the matching regional endpoint.' }), undefined)
  assert.equal(get({ details: [{ reason: 'REGION_REQUIRED' }], message: 'Specify a valid region.' }), undefined)
  assert.equal(get({ code: 'resource_exhausted', message: 'Quota for the region was exceeded.' }), 'quota')
  assert.equal(get({ details: [{ reason: 'API_KEY_INVALID' }] }), 'key')
})

test('a provider location denial on 403 does not rotate through other keys', async () => {
  const { transcribe } = await import('../src/transcription.js')
  const original = globalThis.fetch
  let calls = 0
  try {
    globalThis.fetch = async () => {
      calls++
      return Response.json({ error: { message: 'User location is not supported for the API use.' } }, { status: 403 })
    }
    await assert.rejects(
      transcribe({ provider: 'gemini', key: 'AQ.test-one', spares: ['AQ.test-two'], confirmed: true },
        new Blob([new Uint8Array([1,2,3])]), new AbortController().signal),
      error => error.cause.kind === 'region' && error.cause.status === 403,
    )
    assert.equal(calls, 1)
  } finally {
    globalThis.fetch = original
  }
})
