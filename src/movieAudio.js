import { wav } from './audio'

function mono(buffer) {
  const mix = new Float32Array(buffer.length)
  for (let i = 0; i < buffer.numberOfChannels; i++) {
    const channel = buffer.getChannelData(i)
    for (let j = 0; j < channel.length; j++) mix[j] += channel[j] / buffer.numberOfChannels
  }
  return mix
}
export async function openMedia(file) {
  const { ALL_FORMATS, AudioBufferSink, BlobSource, Input } = await import('mediabunny')
  const input = new Input({ source: new BlobSource(file), formats: ALL_FORMATS })
  try {
    const tracks = await input.getAudioTracks()
    let selected
    for (const track of tracks) {
      if (!(await track.canDecode())) continue
      if (!selected) selected = track
      if (['eng', 'en'].includes(await track.getLanguageCode())) {
        selected = track
        break
      }
    }
    if (!selected) throw Error()
    const duration = (await selected.getDurationFromMetadata()) || (await selected.computeDuration())
    const sink = new AudioBufferSink(selected)
    return {
      duration,
      close: () => input.dispose(),
      async extract(from, to, signal) {
        // Only read/decode packets from the requested time window, never render video.
        let samples, rate
        for await (const { buffer, timestamp } of sink.buffers(Math.max(0, from - 0.2), to)) {
          if (signal.aborted) throw new DOMException('Cancelled', 'AbortError')
          if (!samples) {
            rate = buffer.sampleRate
            samples = new Float32Array(Math.ceil((to - from) * rate))
          }
          const pos = Math.round((timestamp - from) * rate)
          const lo = Math.max(0, -pos),
            hi = Math.min(buffer.length, samples.length - pos)
          if (hi > lo) samples.set(mono(buffer).subarray(lo, hi), Math.max(0, pos))
        }
        if (!samples) throw Error()
        return { samples, rate, origin: from }
      },
    }
  } catch {
    input.dispose()
    // Short clips can also be decoded by Web Audio on browsers without WebCodecs.
    if (file.size <= 12 * 1024 * 1024) {
      try {
        const decoder = new OfflineAudioContext(1, 1, 24000)
        const buffer = await decoder.decodeAudioData(await file.arrayBuffer())
        const samples = mono(buffer),
          rate = buffer.sampleRate
        return {
          duration: buffer.duration,
          async extract(from, to) {
            return {
              samples: samples.subarray(Math.round(from * rate), Math.ceil(to * rate)),
              rate,
              origin: from,
            }
          },
        }
      } catch {}
    }
    throw Error(
      'Không đọc được phần âm thanh. Thử tệp MP3, WAV hoặc MP4 có âm thanh AAC trong trình duyệt mới hơn.',
    )
  }
}

export async function loadAudio(movie, cue, offset, signal) {
  if (movie?.media) {
    const start = cue.start + offset,
      end = cue.end + offset
    if (start >= movie.media.duration || end <= 0)
      throw Error('Mốc thời gian câu này vượt quá độ dài tệp âm thanh. Hãy chỉnh độ lệch phụ đề hoặc chọn câu khác.')
    try {
      return await movie.media.extract(
        Math.max(0, start - 1.5),
        Math.min(movie.media.duration, end + 1.5),
        signal,
      )
    } catch {
      throw Error('Không tách được đoạn âm thanh này. Hãy kiểm tra thời gian phụ đề.')
    }
  }
  const res = await fetch(window.speaklyAudio?.[cue.url] ?? cue.url, { signal })
  if (!res.ok) throw Error('Chưa tải được đoạn phim. Hãy thử lại.')
  const decoder = new OfflineAudioContext(1, 1, 24000)
  const buffer = await decoder.decodeAudioData(await res.arrayBuffer())
  return { samples: mono(buffer), rate: buffer.sampleRate, origin: cue.origin ?? 0 }
}
export function slice(audio, start, end) {
  const { samples, rate, origin } = audio
  const clip = samples.subarray(
    Math.max(0, Math.round((start - origin) * rate)),
    Math.max(0, Math.round((end - origin) * rate)),
  )
  return wav([clip], rate)
}
