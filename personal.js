// Only for an owner-authenticated Cloud preview, or a test on loopback.
// Dist is static and never contains credentials.
import { preview } from 'vite'
import { readFileSync } from 'node:fs'
import { sendStudyCapability, studyPackPath } from './scripts/study-capabilities.mjs'
import { readKeys } from './src/env.js'
import { models } from './src/gemini.js'
import { Readable } from 'node:stream'
import {
  startTrace, providerTrace, finishTrace, idHeader, providerFailure, validProviderBody, receiveClientError,
} from './worker/errors.js'
const origin = process.env.SPEAKLY_PREVIEW_ORIGIN
if (
  !/^https:\/\/[a-z0-9-]+--3000--preview\.chatgpt\.site$/.test(origin) &&
  origin !== 'http://127.0.0.1:4184'
)
  throw Error('Provide the owner-only preview origin without a trailing slash.')
const cloud = origin.startsWith('https:')
const keys = readKeys(readFileSync('.env', 'utf8'))
const api = 'https://generativelanguage.googleapis.com/v1beta/'
const groq = 'https://api.groq.com/openai/v1/'
function allowed(provider, url, data) {
  if (provider === 'groq')
    return (
      (url === groq + 'chat/completions' && data?.model === 'qwen/qwen3.8-27b') ||
      (url === groq + 'audio/transcriptions' &&
        data?.model === 'whisper-large-v3-turbo' &&
        typeof data.wav === 'string') ||
      (url === groq + 'audio/speech' && data?.model === 'canopylabs/orpheus-v1-english')
    )
  if (url === api + 'auth_tokens')
    return (
      data?.uses === 1 && data.bidiGenerateContentSetup?.model === 'models/gemini-transcribe-live-1'
    )
  if (url === api + 'interactions')
    return (
      data?.store === false && ['gemini-transcribe-1', 'gemini-3.8-flash-lite-tts'].includes(data.model)
    )
  if (!data)
    return (
      url.startsWith(api + 'models?pageSize=1000') &&
      /^models\?pageSize=1000(?:&pageToken=[a-zA-Z0-9.%_~+-]+)?$/.test(url.slice(api.length))
    )
  return models.some((m) => url === api + 'models/' + m + ':generateContent')
}
async function relay(req, res, trace) {
  const chunks = []
  let bytes = 0
  for await (const chunk of req) {
    bytes += chunk.length
    if (bytes > 20 * 1024 * 1024) {
      res.writeHead(413)
      res.end()
      return
    }
    chunks.push(chunk)
  }
  const { slot, url, data } = JSON.parse(Buffer.concat(chunks).toString())
  const match = String(slot).match(/^server-(gemini|groq)-([1-9]\d*)$/)
  const provider = match?.[1]
  const key = match && keys[provider][+match[2] - 1]
  if (!key || typeof url !== 'string' || !allowed(provider, url, data)) {
    res.writeHead(403)
    res.end()
    return
  }
  const controller = new AbortController()
  res.once('close', () => controller.abort())
  let form
  if (url === groq + 'audio/transcriptions') {
    const audio = Buffer.from(data.wav, 'base64')
    if (
      audio.length < 44 ||
      String.fromCharCode(...audio.subarray(0, 4)) !== 'RIFF' ||
      String.fromCharCode(...audio.subarray(8, 12)) !== 'WAVE'
    )
      throw Error('Invalid audio')
    form = new FormData()
    form.append('file', new Blob([audio], { type: 'audio/wav' }), 'recording.wav')
    form.append('model', 'whisper-large-v3-turbo')
    form.append('language', 'en')
    form.append('response_format', 'verbose_json')
    form.append('timestamp_granularities[]', 'word')
  }
  providerTrace(trace, url, data?.model)
  const response = await fetch(url, {
    method: data ? 'POST' : 'GET',
    redirect: 'error',
    signal: AbortSignal.any([controller.signal, AbortSignal.timeout(85000)]),
    headers: {
      ...(form ? {} : { 'Content-Type': 'application/json' }),
      ...(provider === 'gemini' ? { 'x-goog-api-key': key } : { Authorization: 'Bearer ' + key }),
    },
    body: form || (data ? JSON.stringify(data) : undefined),
  })
  trace.upstreamStatus = response.status
  const retry = response.headers.get('retry-after')
  if (retry) res.setHeader('Retry-After', retry)
  if (!response.ok) {
    const failure = await providerFailure(trace, response)
    res.writeHead(response.status, { 'Content-Type': 'application/json' })
    res.end(JSON.stringify(failure))
    return
  }
  trace.stage = 'decode'
  const buffer = Buffer.from(await response.arrayBuffer())
  const audio = response.headers.get('content-type')?.startsWith('audio/')
  if (!validProviderBody(buffer, key, audio)) throw Error('Invalid provider response')
  res.writeHead(200, { 'Content-Type': audio ? 'audio/wav' : 'application/json' })
  res.end(buffer)
}
await preview({
  configFile: false,
  envFile: false,
  preview: {
    host: cloud ? '0.0.0.0' : '127.0.0.1',
    port: cloud ? 3000 : 4184,
    strictPort: true,
    cors: false,
    allowedHosts: [new URL(origin).hostname],
    headers: { 'Permissions-Policy': 'microphone=(self)' },
  },
  plugins: [
    {
      name: 'speakly-owner',
      configurePreviewServer(server) {
        server.middlewares.use((req, res, next) => {
          // This preview is reachable only under the owner's existing access controls.
          if (!sendStudyCapability(req, res, true)) next()
        })
        server.middlewares.use('/__speakly', async (req, res) => {
          const trace = startTrace(req.url.slice(1).split('?')[0])
          res.setHeader(idHeader, trace.requestId)
          res.once('finish', () => finishTrace(trace, res.statusCode))
          res.setHeader('Cache-Control', 'no-store')
          res.setHeader('Cross-Origin-Resource-Policy', 'same-origin')
          res.setHeader('X-Content-Type-Options', 'nosniff')
          if (
            req.method !== 'POST' ||
            req.headers.origin !== origin ||
            req.headers['x-speakly'] !== 'personal' ||
            (req.headers['sec-fetch-site'] && req.headers['sec-fetch-site'] !== 'same-origin')
          ) {
            res.writeHead(403)
            res.end()
            return
          }
          try {
            if (req.url === '/error') {
              res.writeHead(await receiveClientError(trace, req.headers['content-type'], Readable.toWeb(req)))
              res.end()
            } else if (req.url === '/study') {
              let data
              try {
                data = readFileSync(studyPackPath)
              } catch {
                res.writeHead(404)
                res.end()
                return
              }
              res.setHeader('Content-Type', 'application/json')
              res.end(data)
            } else if (req.url === '/config') {
              res.setHeader('Content-Type', 'application/json')
              res.end(
                JSON.stringify({
                  gemini: keys.gemini.length,
                  groq: keys.groq.length,
                  orpheus: keys.orpheus,
                }),
              )
            } else if (req.url === '/provider') await relay(req, res, trace)
            else {
              res.writeHead(404)
              res.end()
            }
          } catch (error) {
            trace.reason = trace.stage === 'request' ? 'bad_request' :
              error?.name === 'TimeoutError' ? 'timeout' : trace.stage === 'decode' ? 'decode' : 'network'
            if (!res.headersSent) res.writeHead(trace.stage === 'request' ? 400 : 502,
              trace.reason === 'decode' ? { 'Content-Type': 'application/json' } : {})
            res.end(trace.reason === 'decode' ? JSON.stringify({ error: { reason: 'schema' } }) : undefined)
          }
        })
      },
    },
  ],
})
console.log('Speakly private preview ready')
