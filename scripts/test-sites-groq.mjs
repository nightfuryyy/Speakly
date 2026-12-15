// Exercise the production bundle and real relay routing without provider access.
import assert from 'node:assert/strict'
import worker from '../dist/server/index.js'
const origin = 'https://fixture.chatgpt.site'
const runtime = { GEMINI_API_KEY_1: 'AQ.fixture', GROQ_API_KEY_1: 'gsk_fixture' }
const audio = Buffer.alloc(48)
audio.write('RIFF', 0)
audio.write('WAVE', 8)
const wav = audio.toString('base64')
const request = (slot, url, data) => new Request(origin + '/__speakly/provider', {
  method: 'POST', headers: { 'x-speakly': 'personal', 'Content-Type': 'application/json', origin },
  body: JSON.stringify({ slot, url, data }),
})
const paths = []
const fetch = globalThis.fetch
try {
  globalThis.fetch = async (url, init) => {
    paths.push(url)
    if (url.includes('googleapis')) return Response.json({
      error: { status: 'FAILED_PRECONDITION', message: 'User location is not supported for the API use.' },
    }, { status: 400 })
    if (url.endsWith('/audio/transcriptions')) {
      assert(init.body instanceof FormData)
      assert.deepEqual(Buffer.from(await init.body.get('file').arrayBuffer()), audio)
      return Response.json({ text: 'Tea please.' })
    }
    assert.equal(JSON.parse(init.body).messages[0].content, 'Tea please.')
    assert.equal(JSON.parse(init.body).response_format.type, 'json_object')
    return Response.json({ choices: [{ message: { content: '{"usage":"Fixture."}' } }] })
  }
  const first = await worker.fetch(request('server-gemini-1', 'https://generativelanguage.googleapis.com/v1beta/interactions', {
    model: 'gemini-transcribe-1', store: false, input: [{ type: 'audio', data: wav }],
  }), runtime)
  assert.equal(first.status, 400)
  assert.equal((await first.json()).error.reason, 'region')
  assert.equal(paths.length, 1)
  assert.equal((await worker.fetch(request('server-groq-1', 'https://api.groq.com/openai/v1/audio/transcriptions', {
    model: 'whisper-large-v3-turbo', wav,
  }), runtime)).status, 200)
  assert.equal((await worker.fetch(request('server-groq-1', 'https://api.groq.com/openai/v1/chat/completions', {
    model: 'qwen/qwen3.8-27b', messages: [{ role: 'user', content: 'Tea please.' }],
    response_format: { type: 'json_object' },
  }), runtime)).status, 200)
  assert.equal(paths.length, 3)
  console.log('Packaged Worker: Gemini region error, Groq audio transcription, text-only Groq feedback passed.')
} finally {
  globalThis.fetch = fetch
}
