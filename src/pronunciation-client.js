import { hasAudibleSignal, maxSeconds } from './pronunciation-quality.js'

let worker, pending, counter = 0, release
const clearWorker = () => { worker?.terminate(); worker = undefined }

export async function scorePronunciation(blob, target, signal) {
  const Offline = window.OfflineAudioContext || window.webkitOfflineAudioContext
  if (!Offline || !window.Worker || !window.isSecureContext || location.protocol === 'file:') {
    return { status: 'unsupported' }
  }
  if (blob.size > 24 * 1024 * 1024) return { status: 'duration' }
  let decoded
  try {
    const context = new Offline(1, 1, 16000)
    decoded = await context.decodeAudioData(await blob.arrayBuffer())
  } catch { return { status: 'audio' } }
  if (decoded.duration > maxSeconds) return { status: 'duration' }
  signal.throwIfAborted()
  let samples
  if (decoded.sampleRate === 16000 && decoded.numberOfChannels === 1) {
    samples = decoded.getChannelData(0).slice()
  } else {
    const resample = new Offline(1, Math.max(1, Math.ceil(decoded.duration * 16000)), 16000)
    const src = resample.createBufferSource()
    src.buffer = decoded
    src.connect(resample.destination)
    src.start()
    samples = (await resample.startRendering()).getChannelData(0).slice()
  }
  signal.throwIfAborted()
  if (!hasAudibleSignal(samples)) return { status: 'unclear' }

  if (pending) return { status: 'unavailable' }
  clearTimeout(release)
  if (!worker) worker = new Worker(new URL('./pronunciation.worker.js', import.meta.url), { type: 'module' })
  return new Promise((resolve, reject) => {
    pending = true
    const id = ++counter
    const finish = (status, words) => {
      if (!pending) return
      pending = false
      clearTimeout(timeout)
      signal.removeEventListener('abort', abort)
      if (status === 'unavailable' || status === 'cancelled') clearWorker()
      else release = setTimeout(clearWorker, 45_000)
      if (status === 'cancelled') reject(signal.reason)
      else resolve({ status, words })
    }
    const abort = () => finish('cancelled')
    const timeout = setTimeout(() => finish('unavailable'), 120_000)
    signal.addEventListener('abort', abort, { once: true })
    worker.onerror = () => finish('unavailable')
    worker.onmessage = ({ data }) => {
      if (data.id === id) finish(data.error ? 'unavailable' : data.words ? 'scored' : 'unclear', data.words)
    }
    try { worker.postMessage({ id, samples, target }, [samples.buffer]) }
    catch { finish('unavailable') }
  })
}
