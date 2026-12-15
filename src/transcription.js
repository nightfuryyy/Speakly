import { providerFetch, isSlot } from './provider.js'
import { pooled, requestId } from './quota.js'
const base = 'https://generativelanguage.googleapis.com/v1beta/'
const liveModel = 'gemini-transcribe-live-1'
const recordedModel = 'gemini-transcribe-1'
const setup = {
  model: 'models/' + liveModel,
  generationConfig: { responseModalities: ['TEXT'] },
  inputAudioTranscription: { languageCodes: ['en-US'] },
}
const explanations = {
  region: 'Google không hỗ trợ khu vực gửi yêu cầu này. Đổi bản ghi sẽ không giải quyết được lỗi.',
  billing: 'Google yêu cầu cấu hình gói hoặc thanh toán cho dự án này. Kiểm tra trong Google AI Studio.',
  key: 'Google từ chối thông tin xác thực. Kiểm tra Cài đặt AI.',
  quota: 'Google từ chối yêu cầu do hạn mức hoặc gói dịch vụ.',
  duration: 'Google báo độ dài bản ghi chưa phù hợp. Hãy thử một câu ngắn, rõ tiếng.',
  sample_rate: 'Google không nhận tần số lấy mẫu của bản ghi.',
  audio: 'Google không đọc được dữ liệu âm thanh.',
  model: 'Google từ chối model đã chọn. Hãy kiểm tra quyền truy cập model.',
  schema: 'Google không chấp nhận cấu hình yêu cầu chép lời.',
  permission: 'Dự án chưa có quyền thực hiện yêu cầu này.',
}

export function transcriptionReason(info) {
  const message = typeof info?.error?.message === 'string' ? info.error.message : ''
  const details = Array.isArray(info?.error?.details) ? info.error.details : []
  const reason = info?.error?.reason
  if (typeof reason === 'string' && Object.hasOwn(explanations, reason)) return reason
  const codes = [reason, info?.error?.code, info?.error?.status, ...details.map((detail) => detail?.reason)]
    .filter(code => typeof code === 'string').map(code => code.toUpperCase())
  if (
    /API_KEY_INVALID|API key not valid/i.test(message) ||
    codes.some((code) => code === 'UNAUTHENTICATED' || /^API_KEY_/.test(code))
  )
    return 'key'
  if (
    codes.some((code) => /^(RATE_LIMIT_EXCEEDED|RESOURCE_EXHAUSTED)$|QUOTA/.test(code)) ||
    /\bquota\b/i.test(message)
  )
    return 'quota'
  // A precondition or a reference to a region is not proof of a geographic
  // restriction. Distinguish explicit billing conditions from location denial.
  if (codes.some(code => /^(?:BILLING_DISABLED|BILLING_NOT_ENABLED|BILLING_REQUIRED)$/.test(code)) ||
      /\b(?:billing (?:must be enabled|is not enabled|is disabled|is required)|(?:enable|activate|set up) billing|paid (?:plan|tier) (?:is )?required)\b/i.test(message))
    return 'billing'
  if (codes.some(code => /^(?:(?:USER_|CALLER_|API_)?(?:LOCATION|REGION|COUNTRY)_NOT_SUPPORTED|UNSUPPORTED_(?:LOCATION|REGION|COUNTRY)|GEO(?:GRAPHIC)?_RESTRICTION)$/.test(code)) ||
      /\b(?:user|caller|request)\s+(?:location|region|country)\s+is\s+(?:not supported|unsupported)\b|\b(?:api|model|service)\s+(?:use\s+)?is\s+not\s+(?:available|supported)\s+(?:in|from)\s+(?:your|this|the caller['’]s)\s+(?:location|region|country)\b/i.test(message))
    return 'region'
  if (codes.includes('PERMISSION_DENIED')) return 'permission'
}

async function google(settings, model, route, body, signal, recording) {
  const keep = model === recordedModel ? ' Bản ghi vẫn còn trên màn hình này.' : ''
  const res = await pooled(
    settings,
    'Gemini',
    model,
    (key) =>
      providerFetch(base + route, {
        method: 'POST',
        redirect: 'error',
        credentials: 'omit',
        signal,
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
        body: JSON.stringify(body),
      }),
    signal,
    { recording, reason: transcriptionReason,
      stopRotation: data => ['region', 'billing'].includes(transcriptionReason(data)) },
  ).catch((error) => {
    if (recording) throw error
    const status = error?.cause?.status
    if (![400, 401, 403, 429].includes(status)) throw error
    const kind = transcriptionReason(error.cause.info) || (status === 401 ? 'key' : '')
    const explanation = status !== 429 && Object.hasOwn(explanations, kind)
      ? explanations[kind]
      : error.message
    throw Error(model + ' (HTTP ' + status + '). ' + explanation + keep, { cause: { kind, model, status } })
  })
  if (!res.ok) {
    const kind = transcriptionReason(await res.json().catch(() => null))
    const reason =
      res.status >= 500
        ? 'Kết nối giữa máy chủ và Gemini bị gián đoạn. Hãy thử lại sau ít phút.'
        : res.status === 413
          ? 'Tệp ghi âm quá lớn. Hãy thử đoạn ngắn hơn.'
          : Object.hasOwn(explanations, kind)
            ? explanations[kind]
            : 'Gemini chưa xử lý được yêu cầu này. Chưa xác định được nguyên nhân.'
    const id = requestId(res)
    const diagnostic = id ? ' Mã đối chiếu: ' + id + '.' : ''
    throw Error(model + ' (HTTP ' + res.status + '). ' + reason + keep + diagnostic,
      { cause: { kind, model, status: res.status } })
  }
  return model === recordedModel ? res.json().catch(invalidTranscript) : res.json()
}

// Validate provider values before they can reach either React or another
// provider's prompt. No coercion of objects, partial timestamps or hidden text.
function invalidTranscript() {
  throw Error('Bản chép lời không hợp lệ. Bản ghi vẫn còn trên màn hình này.', { cause: { kind: 'schema' } })
}

function visibleText(value, limit = 8000) {
  if (typeof value !== 'string' || value.length > limit || !/[^\s\p{Cf}\p{Cc}]/u.test(value))
    invalidTranscript()
  return value.trim()
}

function list(value) {
  if (value === undefined) return []
  if (!Array.isArray(value) || value.length > 2000 ||
      value.some(item => !item || typeof item !== 'object' || Array.isArray(item))) invalidTranscript()
  return value
}

function seconds(value) {
  if (typeof value === 'number') return value
  if (typeof value !== 'string' || !/^\d+(?:\.\d+)?s?$/.test(value)) invalidTranscript()
  return Number(value.replace(/s$/, ''))
}

function timedWord(value, from, to) {
  if (!Number.isFinite(from) || !Number.isFinite(to) || from < 0 || to <= from || to > 120)
    invalidTranscript()
  return { word: visibleText(value, 200), from, to }
}
function base64(bytes) {
  let data = ''
  for (let i = 0; i < bytes.length; i += 8192)
    data += String.fromCharCode(...bytes.subarray(i, i + 8192))
  return btoa(data)
}
// No target sentence, hints or vocabulary bias go to either recognizer.
export async function transcribe(settings, blob, signal, recording) {
  const data = await google(
    settings,
    recordedModel,
    'interactions',
    {
      model: recordedModel,
      store: false,
      input: [
        {
          type: 'audio',
          mime_type: 'audio/wav',
          data: base64(new Uint8Array(await blob.arrayBuffer())),
        },
      ],
      generation_config: {
        transcription_config: {
          language_codes: ['en-US'],
          mode: { type: 'verbatim', timestamp_granularities: ['word'] },
        },
      },
    },
    signal,
    recording,
  )
  const steps = list(data?.steps).flatMap(step => list(step.content))
  const parts = steps.length ? steps : list(data?.outputs)
  const text = visibleText(parts.length
    ? parts.map(part => visibleText(part.text)).join(' ')
    : data?.output_text)
  const timings = parts.flatMap(part => list(part.annotations))
    .filter(a => a.type === 'word_info')
    .map(a => timedWord(a.text, seconds(a.start_offset), seconds(a.end_offset)))
  return { text, timings, source: 'Gemini Transcribe 1' }
}
// Each message contains signed 16-bit little-endian PCM. Keep fractional
// offsets across input buffers, even on devices recording at 44.1 kHz.
function convert() {
  let sum = 0,
    count = 0,
    tick = 0
  return (chunk, rate) => {
    const bytes = new Uint8Array(2 * Math.ceil((chunk.length * 16000) / rate))
    const view = new DataView(bytes.buffer)
    let pos = 0
    for (const sample of chunk) {
      sum += sample
      count++
      tick += 16000
      if (tick >= rate) {
        view.setInt16(pos, Math.max(-1, Math.min(1, sum / count)) * 32767, true)
        pos += 2
        tick -= rate
        sum = 0
        count = 0
      }
    }
    return base64(bytes.subarray(0, pos))
  }
}
export function liveSession(settings, signal, update) {
  const pcm = convert(),
    controller = new AbortController()
  let ws,
    ready = false,
    ended = false,
    closed = false,
    final = '',
    draft = '',
    timer,
    idle
  const queue = []
  let queuedBytes = 0
  let resolve
  const result = new Promise((done) => {
    resolve = done
  })
  function finish(error) {
    if (closed) return
    closed = true
    clearTimeout(timer)
    clearTimeout(idle)
    controller.abort()
    queue.length = 0
    if (ws) ws.close()
    resolve({ text: final.trim(), error, source: 'Gemini Transcribe Live 1', timings: [] })
  }
  signal.addEventListener('abort', () => finish(), { once: true })
  const failure = 'Chế độ nhận diện trực tiếp bị gián đoạn. Bạn có thể nhận diện lại bản ghi.'
  function send(input) {
    if (closed) return
    if (!ready) {
      queuedBytes += input.audio?.data?.length || 0
      if (queuedBytes > 1024 * 1024) { finish(failure); return }
      queue.push(input)
      return
    }
    if (ws.readyState !== 1 || ws.bufferedAmount > 1024 * 1024) {
      finish(failure)
      return
    }
    try {
      ws.send(JSON.stringify({ realtimeInput: input }))
    } catch {
      finish(failure)
    }
  }
  function settle() {
    clearTimeout(idle)
    if (final && !draft) idle = setTimeout(() => finish(), 1000)
  }
  function receive(event) {
    if (closed) return
    try {
      const msg = JSON.parse(
        typeof event.data === 'string' ? event.data : new TextDecoder().decode(event.data),
      )
      if (msg.error) {
        finish(failure)
        return
      }
      if (msg.setupComplete) {
        ready = true
        clearTimeout(timer)
        queuedBytes = 0
        for (const item of queue.splice(0)) send(item)
        if (ended) endStream()
        return
      }
      const sc = msg.serverContent
      if (!sc) return
      if (sc.inputTranscription?.text) {
        final = (final + ' ' + sc.inputTranscription.text.trim()).trim()
        draft = ''
      }
      if (sc.interimInputTranscription?.text) draft = sc.interimInputTranscription.text
      update([final, draft].filter(Boolean).join(' '))
      if (ended) settle()
    } catch {
      finish(failure)
    }
  }
  function endStream() {
    send({ audioStreamEnd: true })
    clearTimeout(timer)
    timer = setTimeout(() => finish(draft || !final ? failure : null), 5500)
    if (final && !draft) idle = setTimeout(() => finish(), 1800)
  }
  async function connect() {
    timer = setTimeout(() => finish(failure), 13000)
    try {
      const token = await google(
        settings,
        liveModel,
        'auth_tokens',
        { uses: 1, bidiGenerateContentSetup: setup },
        controller.signal,
      )
      if (closed) return
      if (typeof token.liveTicket === 'string' && /^[a-f0-9]{48}$/.test(token.liveTicket)) {
        ws = new WebSocket('wss://speakly-gemini-probe-sg.onrender.com/live', ['speakly-live', token.liveTicket])
      } else {
        if (!token.name) throw Error(failure)
        ws = new WebSocket(
          'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained?access_token=' +
            encodeURIComponent(token.name),
        )
      }
      ws.binaryType = 'arraybuffer'
      ws.onopen = () => {
        if (!closed) ws.send(JSON.stringify({ setup }))
      }
      ws.onmessage = receive
      ws.onclose = () => finish(ended && final && !draft ? null : failure)
      ws.onerror = () => finish(failure)
    } catch (e) {
      finish(e instanceof TypeError || e.name !== 'Error' ? failure : e.message)
    }
  }
  connect()
  return {
    push(chunk, rate) {
      if (!closed && !ended)
        send({ audio: { mimeType: 'audio/pcm;rate=16000', data: pcm(chunk, rate) } })
    },
    async end() {
      ended = true
      if (ready && !closed) endStream()
      return result
    },
    result,
  }
}

// Used by explicit Groq transcription or the disclosed recording fallback.
export async function transcribeWhisper(settings, blob, signal, recording) {
  const model = 'whisper-large-v3-turbo'
  const url = 'https://api.groq.com/openai/v1/audio/transcriptions'
  const response = await pooled(
    settings,
    'Groq',
    model,
    async (key) => {
      const managed = isSlot(key)
      const headers = { Authorization: 'Bearer ' + key }
      let body
      if (managed) {
        headers['Content-Type'] = 'application/json'
        body = JSON.stringify({ model, wav: base64(new Uint8Array(await blob.arrayBuffer())) })
      } else {
        body = new FormData()
        body.append('file', blob, 'recording.wav')
        body.append('model', model)
        body.append('language', 'en')
        body.append('response_format', 'verbose_json')
        body.append('timestamp_granularities[]', 'word')
      }
      signal?.throwIfAborted()
      recording?.guard()
      return providerFetch(url, {
        method: 'POST',
        signal,
        credentials: 'omit',
        redirect: 'error',
        headers,
        body,
      })
    },
    signal,
    { recording, reason: transcriptionReason },
  )
  if (!response.ok) throw Error('Groq Whisper chưa xử lý được bản ghi (HTTP ' + response.status + ').')
  const result = await response.json().catch(invalidTranscript)
  const text = visibleText(result?.text)
  const timings = list(result?.words).map(w => timedWord(w.word, w.start, w.end))
  return { text, timings, source: 'Groq Whisper Large v3 Turbo' }
}
