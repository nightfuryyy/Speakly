// Run: node --test tests/songs.node.js (PORTABLE=1 checks the offline audio too).
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { lineStarts, melodyAudio } from '../src/songAudio.js'
import { localAnswer } from '../src/guide.js'

const songs = JSON.parse(readFileSync('src/songs.json'))

test('unique song links, bilingual content and one unambiguous gap per exercise', () => {
  assert.equal(new Set(songs.map((s) => s.id)).size, songs.length)
  assert.ok(songs.some((s) => s.audio) && songs.some((s) => s.melody))
  for (const song of songs) {
    assert.match(song.id, /^[a-z0-9-]+$/)
    assert.ok(song.title && song.level && song.topic && song.promptVI)
    assert.ok(song.lines.length && song.phrases.length && song.cloze.length)
    for (const { en, vi } of [...song.lines, ...song.phrases]) assert.ok(en.trim() && vi.trim())
    assert.equal(new Set(song.cloze.map((q) => q.lineIndex)).size, song.cloze.length)
    for (const { lineIndex, answer, choices } of song.cloze) {
      assert.equal(song.lines[lineIndex].en.split(answer).length, 2)
      assert.ok(choices.length >= 2 && choices.includes(answer))
      assert.equal(new Set(choices).size, choices.length)
    }
    const starts = lineStarts(song)
    assert.equal(starts.length, song.lines.length)
    assert.equal(starts[0], 0)
    assert.ok(starts.slice(1).every((start, i) => start > starts[i]))
  }
})

test('recordings are local, credited, and embedded in the portable build', () => {
  const html = process.env.PORTABLE && readFileSync('Speakly.html', 'utf8')
  for (const { audio } of songs.filter((s) => s.audio)) {
    const path = '/audio/songs/' + audio.file
    const mp3 = readFileSync('public' + path)
    assert.ok(mp3.length > 5000 && audio.credit)
    assert.equal(new URL(audio.source).protocol, 'https:')
    assert.equal(new URL(audio.licenseUrl).protocol, 'https:')
    if (html)
      assert.ok(
        html.includes('"' + path + '":"data:audio/mpeg;base64,' + mp3.toString('base64') + '"'),
      )
  }
})

test('every instrumental cue has audible PCM and its start matches the score', async () => {
  for (const song of songs.filter((s) => s.melody)) {
    const blob = melodyAudio(song)
    assert.equal(blob.type, 'audio/wav')
    const wav = await blob.arrayBuffer()
    const pcm = new Int16Array(wav, 44)
    const rate = new DataView(wav).getUint32(24, true)
    const starts = lineStarts(song).map((t) => Math.round(t * rate))
    starts.push(pcm.length)
    song.melody.forEach((notes, i) => {
      const samples = pcm.subarray(starts[i], starts[i + 1])
      assert.equal(samples.length, notes.length * Math.round((rate * 60) / song.bpm))
      assert.ok(samples.some((v) => Math.abs(v) > 500))
    })
  }
})

test('song help does not displace the existing settings or import guidance', () => {
  assert.match(localAnswer('bài hát', 0), /Tự nhớ/)
  assert.match(localAnswer('cài đặt AI', 10), /Nạp/)
  assert.match(localAnswer('thêm phim', 10), /SRT/)
})

test('the shared fill-in action respects dictation and explicit song context', () => {
  assert.match(localAnswer('Nghe chép: dùng gợi ý điền từ thế nào?', 10), /Chấm điểm/)
  assert.match(localAnswer('Gợi ý điền từ?', 4), /gõ cả đoạn/)
  assert.match(localAnswer('Điền từ trong bài hát', 4), /Tự nhớ/)
})
