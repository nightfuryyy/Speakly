import assert from 'node:assert/strict'
import { test } from 'node:test'
import { scoreText } from '../src/dictation.js'
import { audioInstructions, audioKinds, audioPrompt, barSeconds, lyricWord, matchesLyric, renderMelody, validateAudio } from '../src/studioAudio.js'
import { dictation, song } from './helpers/studioAudio.js'

test('audio prompts bound passage and song metadata; no imitation or vocal claim', () => {
  assert.deepEqual(audioKinds, ['dictation', 'song'])
  assert.match(audioPrompt('dictation'), /segments.*translations/)
  assert.match(audioPrompt('song'), /lyrics.*notes.*blanks/)
  assert.match(audioInstructions('song'), /Do not quote, translate, imitate/)
  assert.match(audioInstructions('song'), /Do not imply it will sing/)
})
test('schema extracts only validated audio lesson data and rejects unsafe or nonsensical content', () => {
  assert.deepEqual(validateAudio('dictation', { ...dictation, audioUrl: 'https://example.test' }), dictation)
  assert.deepEqual(validateAudio('song', { ...song, key: 'private' }), song)
  for (const invalid of [
    { ...dictation, segments: ['Please bring your new notebook.', 'Please bring your new notebook.'] },
    { ...dictation, segments: [null, dictation.segments[1]] },
    { ...dictation, translations: dictation.segments },
    { ...dictation, translations: ['Gọi số tại https://example.com', 'Chúng ta sẽ bắt đầu lúc chín giờ.'] },
  ]) assert.throws(() => validateAudio('dictation', invalid), SyntaxError)
  for (const invalid of [
    { ...song, notes: [[95, 60, 62, 64], ...song.notes.slice(1)] },
    { ...song, notes: [[60], ...song.notes.slice(1)] },
    { ...song, blanks: [1.5, ...song.blanks.slice(1)] },
    { ...song, blanks: [50, ...song.blanks.slice(1)] },
    { ...song, blanks: [1, 3, 0, 3] },
    { ...song, lyrics: [null, ...song.lyrics.slice(1)] },
  ]) assert.throws(() => validateAudio('song', invalid), SyntaxError)
})
test('checking tolerates case, apostrophe and punctuation and surfaces missed words', () => {
  assert.equal(scoreText([dictation.segments[1]], 'well START the lesson at nine!').score, 100)
  assert.deepEqual(scoreText([dictation.segments[0]], 'Please bring your notebook').totals, { correct: 4, wrong: 0, missing: 1, extra: 0 })
  assert.deepEqual(lyricWord('Sing, it’s fine!', 1), { before: 'Sing, ', word: 'it’s', after: ' fine!' })
  assert.equal(matchesLyric('it’s', "IT'S!"), true)
  assert.equal(matchesLyric('again', 'again now'), false)
})
test('Web Audio-independent renderer emits a bounded playable non-silent WAV', () => {
  const bytes = renderMelody(song.notes)
  const view = new DataView(bytes.buffer)
  assert.equal(new TextDecoder().decode(bytes.slice(0, 4)), 'RIFF')
  assert.equal(view.getUint32(24, true), 16000)
  assert.equal(view.getUint32(40, true), bytes.length - 44)
  const duration = view.getUint32(40, true) / 32000
  assert.ok(duration >= barSeconds * 4 && duration < barSeconds * 4 + 0.3)
  let peak = 0
  for (let i = 44; i < bytes.length; i += 2) peak = Math.max(peak, Math.abs(view.getInt16(i, true)))
  assert.ok(peak > 7000 && peak < 32767)
  assert.throws(() => renderMelody([...song.notes, [0, 60, 60, 60]]), SyntaxError)
})
