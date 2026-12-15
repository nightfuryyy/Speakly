import { analyze } from './coach.js'
import { models } from './gemini.js'
import { temporaryStatus } from './quota.js'
import { transcribe, transcribeWhisper, transcriptionReason } from './transcription.js'

const turns = ['Gemini', 'Groq', 'Groq', 'Gemini']
const maxAutoWait = 120_000

// Positive consent is separate from text fallback and Groq-first mode.
// Missing, unreadable and older implicit preferences are never consent.
export const recordingBackupKey = 'speakly-groq-recording-fallback'
const grant = 'opt-in-v1'
export function recordingPreference() {
  try {
    return localStorage.getItem(recordingBackupKey) === grant &&
      sessionStorage.getItem(recordingBackupKey) !== 'revoked'
  } catch { return false }
}

export function saveRecordingPreference(enabled) {
  try {
    if (enabled) localStorage.setItem(recordingBackupKey, grant)
    else localStorage.removeItem(recordingBackupKey) // Works even at storage quota.
    sessionStorage.removeItem(recordingBackupKey)
    if (localStorage.getItem(recordingBackupKey) === (enabled ? grant : null)) return true
  } catch {}
  // If the browser accepted only part of the change, fail closed on reload.
  try { localStorage.removeItem(recordingBackupKey) } catch {}
  try { sessionStorage.setItem(recordingBackupKey, 'revoked') } catch {}
  return false
}

export function canRetryRecording(settings) {
  return Boolean(settings.provider === 'gemini' && settings.confirmed && settings.key?.trim() &&
    models.includes(settings.model) && (!settings.available || settings.available.includes(settings.model)) &&
    settings.groqConfirmed && settings.groq?.some(key => key?.trim()) &&
    settings.groqRecorded !== true && settings.groqRecordingFallback === true)
}

async function validTake(blob) {
  if (!(blob instanceof Blob) || blob.type !== 'audio/wav' || blob.size <= 44) return false
  const header = new DataView(await blob.slice(0, 44).arrayBuffer())
  // All Speakly microphone and file input goes through the mono PCM encoder.
  return header.getUint32(0) === 0x52494646 && header.getUint32(8) === 0x57415645 &&
    header.getUint16(20, true) === 1 && header.getUint16(22, true) === 1 &&
    header.getUint32(40, true) === blob.size - 44
}

function sleep(ms, signal) {
  signal.throwIfAborted()
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      signal.removeEventListener('abort', cancel)
      resolve()
    }, ms)
    function cancel() {
      clearTimeout(timer)
      reject(signal.reason)
    }
    signal.addEventListener('abort', cancel, { once: true })
  })
}

// A provider timeout is recoverable. Cancelling the parent action never is.
// Reject on abort even when the transport or a JSON reader ignores the signal.
async function stage(signal, ms, run) {
  signal.throwIfAborted()
  const child = new AbortController()
  const cancel = () => child.abort(signal.reason)
  signal.addEventListener('abort', cancel, { once: true })
  const timeout = setTimeout(() => child.abort(Error('Timeout', { cause: { kind: 'timeout' } })), ms)
  try {
    const stopped = new Promise((_, reject) => child.signal.addEventListener(
      'abort', () => reject(child.signal.reason), { once: true },
    ))
    const result = await Promise.race([run(child), stopped])
    child.signal.throwIfAborted()
    return result
  } finally {
    clearTimeout(timeout)
    signal.removeEventListener('abort', cancel)
  }
}

function recoverable({ status, kind, scope }, provider) {
  if (scope === 'relay' || ['billing', 'key', 'permission', 'audio', 'duration', 'sample_rate', 'schema', 'model'].includes(kind))
    return false
  if (kind === 'region') return provider === 'Gemini' && [400, 403].includes(status)
  return kind === 'timeout' || kind === 'network' || temporaryStatus(status)
}

// Closed diagnostic fields only. Never display upstream text, audio or key data.
function failure(provider, phase, { status, kind, scope, requestId, retryAt }) {
  const cause = { provider, phase, status, kind, scope, requestId, retryAt }
  return Error('Recording assessment stopped', { cause })
}

export function recordingMessage(ui, info) {
  const { provider, phase, seconds, status, kind, requestId, retryAt } = info
  if (kind === 'revoked') return ui('Đã dừng vì dự phòng bản ghi đã tắt hoặc không đọc được cài đặt.')
  if (phase === 'wait')
    return ui('Chờ {seconds} giây trước khi thử lại với {provider}.', { provider, seconds })
  if (info.active)
    return ui(phase === 'transcribe' ? '{provider} đang chép lời…' : '{provider} đang nhận xét…', { provider })
  const title = ui(phase === 'transcribe' ? '{provider} không chép được lời' : '{provider} không nhận xét được', { provider })
  const wait = Math.max(0, Math.ceil(((retryAt || 0) - Date.now()) / 1000))
  const advice = (status === 401 || status === 402 || (status === 403 && kind !== 'region') ||
    kind === 'key' || kind === 'billing' || kind === 'permission')
    ? ui('Kiểm tra quyền và gói miễn phí trong Cài đặt AI.')
    : kind === 'region' ? ui('Dịch vụ chưa hỗ trợ tại khu vực này.')
    : wait > 0 && (status === 429 || wait > 5) ? ui('Thử lại sau {seconds} giây.', { seconds: wait })
    : kind === 'timeout' ? ui('Đã hết thời gian chờ.')
    : kind === 'network' ? ui('Kiểm tra kết nối mạng rồi thử lại.')
    : !status && phase === 'transcribe' ? ui('Kiểm tra lại âm thanh và thử lại.')
    : ui('Đã dừng tự động thử lại.')
  return title + (status ? ' (HTTP ' + status + ')' : '') + '. ' + advice + ' ' +
    ui('Bản ghi vẫn còn trên màn hình này.') +
    (requestId ? ' ' + ui('Mã đối chiếu: {id}', { id: requestId }) : '')
}

// One explicit recording review, at most four turns. Each turn continues at
// the first unfinished stage. A completed transcript is never transcribed
// again; feedback recovery after that is text-only, including final Gemini.
export async function reviewRecording({
  settings, blob, reference, transcript = '', signal, onTranscript, onProgress, ...context
}) {
  signal.throwIfAborted()
  if (!canRetryRecording(settings) || !await validTake(blob))
    throw failure('Gemini', 'transcribe', {})
  const recording = {
    slots: new Map(), reason: transcriptionReason,
    // Recheck just before dispatch, even if a storage event was delayed or
    // storage failed in this tab while the retry timer was running.
    guard() {
      if (typeof window !== 'undefined' && !recordingPreference())
        throw Error('Recording fallback disabled', { cause: { kind: 'revoked' } })
    },
  }
  const cooldown = {}
  let spoken = transcript.trim()
  for (const [index, provider] of turns.entries()) {
    signal.throwIfAborted()
    const prior = cooldown[provider]
    while (prior?.retryAt > Date.now()) {
      const delay = prior.retryAt - Date.now()
      // Do not leave a background upload scheduled far into the future.
      if (delay > maxAutoWait) throw failure(provider, prior.phase, prior)
      onProgress?.({ phase: 'wait', provider, seconds: Math.ceil(delay / 1000) })
      await sleep(delay, signal)
    }
    signal.throwIfAborted()
    const groqOnly = provider === 'Groq'
    let phase = spoken ? 'feedback' : 'transcribe'
    try {
      const needsTranscript = !spoken
      if (needsTranscript) {
        onProgress?.({ active: true, phase, provider })
        const transcriber = groqOnly ? transcribeWhisper : transcribe
        const result = await stage(signal, 50_000, ctrl => transcriber(settings, blob, ctrl.signal, recording))
        signal.throwIfAborted()
        spoken = result.text
        onTranscript?.(result)
        phase = 'feedback'
      }
      signal.throwIfAborted()
      onProgress?.({ active: true, phase, provider })
      const attachAudio = !groqOnly && (index === 0 || needsTranscript)
      const response = await stage(signal, 45_000, ctrl => analyze({
        ...context, settings, recording, signal: ctrl, groqOnly, transcript: spoken, text: spoken,
        blob: attachAudio ? blob : null, reference: attachAudio ? reference : null,
      }))
      signal.throwIfAborted()
      return { ...response, textOnly: !attachAudio }
    } catch (error) {
      signal.throwIfAborted()
      const info = error.cause || {}
      if (index === turns.length - 1 || !recoverable(info, provider))
        throw failure(provider, phase, info)
      cooldown[provider] = { ...info, phase, retryAt: Math.max(info.retryAt || 0,
        index === 1 ? Date.now() + 5000 : 0) }
    }
  }
}
