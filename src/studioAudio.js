import { scoreText, words } from './dictation.js'

export const audioKinds = Object.freeze(['dictation', 'song'])

export function audioPrompt(kind) {
  if (kind === 'dictation') return '"segments":["English sentence","English sentence"],"translations":["Vietnamese translation","Vietnamese translation"]'
  if (kind === 'song') return '"lyrics":["Original English lyric line"],"translations":["Vietnamese translation"],"notes":[[60,62,64,67]],"blanks":[0]'
  throw new TypeError('Unknown audio exercise')
}

export function audioInstructions(kind) {
  if (kind === 'dictation') return [
    'Write one original connected dictation passage in 2–5 English sentences that suits the requested CEFR level and scene.',
    'Each segment must be a complete spoken sentence of 4–24 words, without a speaker label, and all segments should tell one coherent short story or explain one idea.',
    'Use ordinary English spelling, avoid unexplained names or words with ambiguous written forms, and spell out numbers where practical.',
    'Provide a faithful natural Vietnamese translation for each segment, keeping details, sequence and times.',
  ].join(' ')
  if (kind === 'song') return [
    'Write a wholly original short English learning song with 4–8 compact, singable lyric lines of 3–10 words each.',
    'Do not quote, translate, imitate or continue any existing song, poem, artist or recording, even if the requested theme names one. Use the learning scenario or a general theme instead.',
    'Keep vocabulary within the requested CEFR level. Use natural collocations, a coherent meaning, and rhyme only when natural.',
    'Give each line a natural Vietnamese translation. For each line generate exactly four MIDI notes, integer pitches drawn from 60,62,64,65,67,69,71,72,74,76. Prefer nearby pitches, begin with a memorable motif, and resolve the last line to 60 or 72.',
    'Choose exactly one meaningful reusable word (not an article) in each line for a cloze exercise. blanks is one zero-based word index per line, counted by words, not punctuation. Contractions count as one word.',
    'The app will play the pitches as a simple instrumental backing track, and can read lyrics separately. Do not imply it will sing.',
  ].join(' ')
  throw new TypeError('Unknown audio exercise')
}

const notes = new Set([60, 62, 64, 65, 67, 69, 71, 72, 74, 76])
function plain(line, minWords, maxWords, maxLen = 210) {
  if (typeof line !== 'string' || line.length > maxLen || /[\p{Cc}\p{Cf}<>{}\x60]|https?:\/\/|www\.|@[\w.]|\b(?:gsk_|sk-)[\w-]{12,}|\bAIza[\w-]{20,}|\bAQ\.[\w.-]{12,}/iu.test(line)) throw new SyntaxError('Invalid exercise text')
  const value = line.trim().replace(/\s+/g, ' ')
  const count = words(value).length
  if (count < minWords || count > maxWords) throw new SyntaxError('Invalid exercise text')
  return value
}
function array(value, min, max = min) {
  if (!Array.isArray(value) || value.length < min || value.length > max || [...value].some(x => x == null)) throw new SyntaxError('Invalid exercise array')
  return value
}
function parallel(left, right) {
  const translations = array(right, left.length).map(s => plain(s, 1, 40))
  // Coarse evidence across the passage keeps placeholders or switched fields out.
  const accented = s => s.normalize('NFC').match(/[ăâđêôơưàáãèéìíòóõùúýĩũ\u1ea0-\u1ef9]/giu)?.length || 0
  if (accented(translations.join(' ')) < accented(left.join(' ')) + left.length) throw new SyntaxError('Invalid translation')
  return translations
}

export function validateAudio(kind, data) {
  if (kind === 'dictation') {
    const segments = array(data?.segments, 2, 5).map(s => plain(s, 4, 24))
    if (new Set(segments.map(s => words(s).join(' ').toLowerCase())).size !== segments.length) throw new SyntaxError('Duplicate dictation segments')
    return { segments, translations: parallel(segments, data.translations) }
  }
  if (kind === 'song') {
    const lyrics = array(data?.lyrics, 4, 8).map(s => plain(s, 3, 10, 110))
    const translations = parallel(lyrics, data.translations)
    const melody = array(data.notes, lyrics.length).map(bar => array(bar, 4).map(pitch => {
      if (!notes.has(pitch)) throw new SyntaxError('Invalid melody pitch')
      return pitch
    }))
    const blanks = array(data.blanks, lyrics.length).map((index, line) => {
      const token = lyricWord(lyrics[line], index)
      if (!token || !/\p{L}/u.test(token.word) || /^(the|a|an)$/i.test(token.word)) throw new SyntaxError('Invalid lyric blank')
      return index
    })
    return { lyrics, translations, notes: melody, blanks }
  }
  throw new TypeError('Unknown audio exercise')
}

// Keep original display punctuation; use the same tokenizer as dictation.
export function lyricWord(line, index) {
  if (!Number.isInteger(index) || index < 0) return null
  const match = [...line.matchAll(/[\p{L}\p{N}]+(?:['’‘ʼ][\p{L}\p{N}]+)*/gu)][index]
  if (!match) return null
  return { before: line.slice(0, match.index), word: match[0], after: line.slice(match.index + match[0].length) }
}

export const matchesLyric = (word, answer) => scoreText([word], answer).score === 100
export const barSeconds = 2.5
const sampleRate = 16000
const tail = 0.28
const hz = midi => 440 * 2 ** ((midi - 69) / 12)
const sine = (f, t) => Math.sin(Math.PI * 2 * f * t)

// Render a short playable instrumental track on-device. The score contains
// only bounded pitches; no URL, file read, mic or external TTS is involved.
export function renderMelody(bars) {
  array(bars, 4, 8).forEach(bar => {
    if (array(bar, 4).some(p => !notes.has(p))) throw new SyntaxError('Invalid melody pitch')
  })
  const frames = Math.ceil((bars.length * barSeconds + tail) * sampleRate)
  const samples = new Float32Array(frames)
  function add(at, duration, wave) {
    const from = Math.round(at * sampleRate)
    for (let i = 0; i < duration * sampleRate && from + i < frames; i++) {
      const t = i / sampleRate
      const ease = Math.min(1, t / 0.02, (duration - t) / 0.09)
      samples[from + i] += wave(t) * Math.max(0, ease)
    }
  }
  const chords = [[48, 55, 60], [45, 52, 57], [41, 48, 53], [43, 50, 55]]
  const beat = barSeconds / 4
  bars.forEach((bar, line) => {
    const at = line * barSeconds
    const chord = chords[line === bars.length - 1 ? 0 : line % chords.length]
    add(at, barSeconds, t => chord.reduce((sum, n) => sum + 0.028 * sine(hz(n), t), 0))
    bar.forEach((pitch, i) => {
      const start = at + beat * i
      const f = hz(pitch)
      add(start, beat + 0.17, t => Math.exp(-2.6 * t) * (0.28 * sine(f, t) + 0.06 * sine(2 * f, t) + 0.026 * sine(3 * f, t)))
      if (i === 0 || i === 2) add(start, beat, t => 0.14 * Math.exp(-3 * t) * sine(hz(chord[0] - 12), t))
      if (i === 1 || i === 3) add(start, 0.12, t => 0.085 * Math.exp(-32 * t) * (sine(1650, t) + sine(3180, t) * 0.55))
    })
  })
  const wav = new Uint8Array(44 + 2 * frames)
  const d = new DataView(wav.buffer)
  const tag = (s, offset) => Array.from(s).forEach((c, i) => wav[offset + i] = c.charCodeAt(0))
  tag('RIFF', 0)
  d.setUint32(4, wav.length - 8, true)
  tag('WAVEfmt ', 8)
  d.setUint32(16, 16, true)
  d.setUint16(20, 1, true)
  d.setUint16(22, 1, true)
  d.setUint32(24, sampleRate, true)
  d.setUint32(28, 2 * sampleRate, true)
  d.setUint16(32, 2, true)
  d.setUint16(34, 16, true)
  tag('data', 36)
  d.setUint32(40, 2 * frames, true)
  for (let i = 0; i < frames; i++) d.setInt16(44 + i * 2, Math.round(32767 * Math.max(-1, Math.min(1, samples[i]))), true)
  return wav
}
