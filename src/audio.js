import { reportError } from './clientErrors.js'

// Mono, 16-bit PCM keeps both playback and the Gemini input independent of browser codecs.
export function wav(chunks, sampleRate) {
  const length = chunks.reduce((n, chunk) => n + chunk.length, 0)
  const buffer = new ArrayBuffer(44 + length * 2)
  const view = new DataView(buffer)
  const label = (i, s) => [...s].forEach((c, j) => view.setUint8(i + j, c.charCodeAt(0)))
  label(0, 'RIFF')
  view.setUint32(4, 36 + length * 2, true)
  label(8, 'WAVEfmt ')
  view.setUint32(16, 16, true)
  view.setUint16(20, 1, true)
  view.setUint16(22, 1, true)
  view.setUint32(24, sampleRate, true)
  view.setUint32(28, sampleRate * 2, true)
  view.setUint16(32, 2, true)
  view.setUint16(34, 16, true)
  label(36, 'data')
  view.setUint32(40, length * 2, true)
  let offset = 44
  for (const chunk of chunks)
    for (const value of chunk) {
      view.setInt16(offset, Math.max(-1, Math.min(1, value)) * 32767, true)
      offset += 2
    }
  return new Blob([buffer], { type: 'audio/wav' })
}

export async function record(signal, onLevel, onDone, maxSeconds = 45, onSamples) {
  const policy = document.permissionsPolicy || document.featurePolicy
  if (policy?.allowsFeature?.('microphone') === false) {
    reportError('denied', 'microphone')
    throw Error('Trang đang chặn quyền dùng micrô. Hãy mở Speakly ở tab riêng.')
  }
  if (!window.isSecureContext) throw Error('Cần kết nối bảo mật để ghi âm. Hãy mở Speakly qua HTTPS.')
  if (!navigator.mediaDevices?.getUserMedia || !window.AudioContext) {
    reportError('unavailable', 'microphone')
    throw Error('Trình duyệt này chưa hỗ trợ ghi âm. Hãy mở Speakly trong trình duyệt khác hoặc dùng tệp ghi âm.')
  }
  if (signal.aborted) return
  let context, stream, processor, timer, startupError, resolveStartup
  function release() {
    clearTimeout(timer)
    resolveStartup?.(false)
    signal.removeEventListener('abort', release)
    stream?.getTracks().forEach((t) => t.stop())
    if (processor) {
      processor.onaudioprocess = null
      processor.disconnect()
    }
    if (context && context.state !== 'closed') context.close().catch(() => {})
  }
  signal.addEventListener('abort', release, { once: true })
  try {
    context = new AudioContext()
    const resumed = context.resume().then(
      () => true,
      () => false,
    )
    stream = await navigator.mediaDevices.getUserMedia({
      audio: { channelCount: 1, echoCancellation: true },
    })
    if (signal.aborted) {
      release()
      return
    }
    // A blocked AudioContext can leave resume pending after mic access was granted.
    const ready = await Promise.race([
      resumed,
      new Promise((resolve) => {
        resolveStartup = resolve
        timer = setTimeout(() => resolve(false), 4000)
      }),
    ])
    resolveStartup = null
    clearTimeout(timer)
    if (signal.aborted) return
    if (!ready || context.state !== 'running') {
      startupError = Error('Không khởi động được âm thanh. Hãy thử lại hoặc dùng tệp ghi âm.')
      throw startupError
    }
    const track = stream.getAudioTracks()[0]
    if (!track || track.readyState === 'ended') throw new DOMException('', 'NotFoundError')
    const source = context.createMediaStreamSource(stream)
    const chunks = []
    let voiced = 0,
      finished = false
    processor = context.createScriptProcessor(2048, 1, 1)
    processor.onaudioprocess = (event) => {
      const chunk = event.inputBuffer.getChannelData(0).slice()
      chunks.push(chunk)
      onSamples?.(chunk, context.sampleRate)
      let sum = 0
      for (const v of chunk) sum += v * v
      const rms = Math.sqrt(sum / chunk.length)
      if (rms > 0.003) voiced += chunk.length
      onLevel(Math.min(1, rms * 13))
    }
    source.connect(processor)
    processor.connect(context.destination)
    const finish = () => {
      if (finished || signal.aborted) return
      finished = true
      release()
      onDone(voiced / context.sampleRate > 0.12 ? wav(chunks, context.sampleRate) : null)
    }
    // An interrupted stream must not replace a usable take with partial audio.
    track.onended = () => {
      if (finished || signal.aborted) return
      finished = true
      release()
      reportError('interrupted', 'microphone')
      onDone(null)
    }
    timer = setTimeout(finish, maxSeconds * 1000)
    return finish
  } catch (err) {
    release()
    if (signal.aborted) return
    reportError(['NotAllowedError', 'SecurityError'].includes(err?.name) ? 'denied' : 'unavailable', 'microphone')
    if (startupError && err === startupError) throw err
    if (!context) throw Error('Không khởi động được âm thanh. Hãy thử lại hoặc dùng tệp ghi âm.')
    const messages = {
      NotAllowedError: 'Chưa có quyền dùng micrô.',
      SecurityError: 'Trình duyệt đang chặn quyền dùng micrô.',
      NotFoundError: 'Máy không tìm thấy micrô. Hãy kết nối hoặc chọn thiết bị thu âm.',
      NotReadableError: 'Không thu được âm thanh từ micrô. Thử đóng ứng dụng khác đang dùng micrô.',
      AbortError: 'Thiết bị đã ngắt kết nối khi đang mở micrô.',
      InvalidStateError: 'Trang chưa sẵn sàng ghi âm. Hãy quay lại tab Speakly rồi thử lại.',
      OverconstrainedError: 'Micrô không hỗ trợ cấu hình ghi âm. Hãy thử chọn thiết bị khác.',
    }
    throw Error(messages[err.name] || 'Không mở được micrô. Kiểm tra thiết bị thu âm.')
  }
}

// Decode locally. The same mono WAV pipeline is used for recordings and uploads.
export async function fileRecording(file, limit) {
  if (!file.size || file.size > 20 * 1024 * 1024) throw Error('Chọn một bản ghi âm tối đa 20 MB.')
  const ctx = new OfflineAudioContext(1, 1, 16000)
  const buffer = await ctx.decodeAudioData(await file.arrayBuffer()).catch(() => null)
  if (!buffer) {
    reportError('decode', 'audio')
    throw Error('Trình duyệt không đọc được âm thanh. Hãy dùng tệp WAV, MP3 hoặc M4A được hỗ trợ.')
  }
  if (buffer.duration > limit + 0.02)
    throw Error('Bản ghi vượt quá ' + limit + ' giây. Cắt đoạn cần luyện rồi thử lại.')
  const output = new Float32Array(buffer.length)
  for (let c = 0; c < buffer.numberOfChannels; c++) {
    const data = buffer.getChannelData(c)
    for (let i = 0; i < data.length; i++) output[i] += data[i] / buffer.numberOfChannels
  }
  if (!output.some((x) => Math.abs(x) > 0.003))
    throw Error('Bản ghi không có tín hiệu âm thanh. Vui lòng chọn tệp khác.')
  return wav([output], buffer.sampleRate)
}

// Restrict uploads to the same 16 kHz mono format on phones and desktop.
// Keep the original for local playback, download and alignment.
const prepared = new WeakMap()
export async function speechUpload(blob) {
  if (prepared.has(blob)) return prepared.get(blob)
  if (typeof OfflineAudioContext !== 'function' || blob.size < 44) return blob
  const header = new DataView(await blob.slice(0, 44).arrayBuffer())
  if (header.getUint32(24, true) === 16000) return blob
  try {
    const compact = await fileRecording(blob, 91)
    prepared.set(blob, compact)
    return compact
  } catch {
    // Some WebKit versions cannot create an offline context during playback.
    return blob
  }
}
