import { reportError } from './clientErrors.js'
import { providerFetch } from './provider.js'
import { pooled } from './quota.js'
const groqBase = 'https://api.groq.com/openai/v1/audio/'
const geminiSpeech = 'gemini-3.8-flash-lite-tts'
const groqSpeech = 'canopylabs/orpheus-v1-english'
const cache = new Map()
export function clearVoice() {
  cache.clear()
}
export function chunks(text, max) {
  let rest = text.trim(),
    parts = []
  while (rest.length > max) {
    const part = rest.slice(0, max)
    const ends = [...part.matchAll(/[.!?;]\s/g)]
    const end = ends.length
      ? ends.at(-1).index + 1
      : part.lastIndexOf(' ') > 0
        ? part.lastIndexOf(' ')
        : max
    parts.push(part.slice(0, end).trim())
    rest = rest.slice(end).trim()
  }
  if (rest) parts.push(rest)
  return parts
}
async function audioRequest(settings, provider, model, url, body, signal) {
  const response = await pooled(
    settings,
    provider,
    model,
    (key) =>
      providerFetch(url, {
        method: 'POST',
        signal,
        credentials: 'omit',
        redirect: 'error',
        headers: {
          ...(provider === 'Groq' ? { Authorization: 'Bearer ' + key } : { 'x-goog-api-key': key }),
          ...(body instanceof FormData ? {} : { 'Content-Type': 'application/json' }),
        },
        body: body instanceof FormData ? body : JSON.stringify(body),
      }, model),
    signal,
  )
  if (response.status === 400 && model === groqSpeech) {
    const data = await response.json().catch(() => null)
    if (/terms acceptance/i.test(data?.error?.message || ''))
      throw Error('Quản trị viên Groq cần chấp nhận điều khoản Orpheus. Xem Giọng AI và tệp khóa.')
  }
  if (!response.ok)
    throw Error(provider + ' không xử lý được âm thanh. Kiểm tra quyền dùng ' + model + ' và kết nối.')
  return response
}
async function generate(settings, input, signal) {
  const groq = settings.voice === 'groq'
  const voice = groq ? settings.groqVoice || 'hannah' : settings.geminiVoice || 'Kore'
  const model = groq ? groqSpeech : geminiSpeech
  const id = JSON.stringify([model, voice, input])
  if (cache.has(id)) return cache.get(id)
  let blob
  if (groq) {
    const orpheus = settings.orpheus
      ? { ...settings, groq: [settings.groq[settings.orpheus - 1]] }
      : settings
    const response = await audioRequest(
      orpheus,
      'Groq',
      model,
      groqBase + 'speech',
      { model, input, voice, response_format: 'wav' },
      signal,
    )
    blob = await response.blob()
  } else {
    const response = await audioRequest(
      settings,
      'Gemini',
      model,
      'https://generativelanguage.googleapis.com/v1beta/interactions',
      {
        model,
        store: false,
        input: [
          {
            type: 'user_input',
            content: [
              {
                type: 'text',
                text: input,
                annotations: [
                  {
                    type: 'speech_metadata',
                    style: 'Natural clear American English, conversational pace.',
                  },
                ],
              },
            ],
          },
        ],
        response_format: { type: 'audio' },
        generation_config: { speech_config: [{ voice }] },
      },
      signal,
    )
    const result = await response.json()
    const data =
      result.steps?.flatMap((s) => s.content || []).find((c) => c.type === 'audio' && c.data)?.data ||
      result.output_audio?.data
    if (!data) {
      reportError('decode', 'voice')
      throw Error('Gemini chưa trả về âm thanh.')
    }
    const raw = atob(data)
    const bytes = new Uint8Array(raw.length)
    for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i)
    blob = new Blob([bytes], { type: 'audio/wav' })
  }
  signal.throwIfAborted()
  if (blob.size < 44 || (await blob.slice(0, 4).text()) !== 'RIFF') {
    reportError('decode', 'voice')
    throw Error('Dịch vụ chưa trả về tệp WAV hợp lệ.')
  }
  if (cache.size >= 24) cache.delete(cache.keys().next().value)
  cache.set(id, blob)
  return blob
}
export async function speech(settings, text, signal) {
  const result = []
  for (const line of chunks(text, settings.voice === 'groq' ? 200 : 1600)) {
    signal.throwIfAborted()
    result.push(await generate(settings, line, signal))
  }
  return result
}
