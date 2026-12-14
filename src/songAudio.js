import { wav } from './audio.js'

// Each score has one row per lyric and one MIDI pitch per beat; zero is a rest.
// Use the same rounded sample count for the audio and for line boundaries.
const sampleRate = 16000
const beatSize = (bpm) => Math.round((60 * sampleRate) / bpm)

export function lineStarts(song) {
  if (song.audio) return song.audio.starts
  let beats = 0
  return song.melody.map((row) => {
    const start = (beats * beatSize(song.bpm)) / sampleRate
    beats += row.length
    return start
  })
}

// Render the instrumental guide only on demand. No remote audio or voice provider.
export function melodyAudio({ bpm, melody }) {
  const length = beatSize(bpm)
  const notes = new Map([[0, new Float32Array(length)]])
  function note(pitch) {
    if (notes.has(pitch)) return notes.get(pitch)
    const samples = new Float32Array(length)
    const frequency = 440 * 2 ** ((pitch - 69) / 12)
    for (let i = 0; i < length; i++) {
      const t = i / sampleRate
      const phase = 2 * Math.PI * frequency * t
      const envelope = Math.min(1, t * 125, (length - i) / 400) * Math.exp(-4 * t)
      samples[i] = envelope * (0.35 * Math.sin(phase) + 0.07 * Math.sin(phase * 2))
    }
    notes.set(pitch, samples)
    return samples
  }
  return wav(melody.flat().map(note), sampleRate)
}
