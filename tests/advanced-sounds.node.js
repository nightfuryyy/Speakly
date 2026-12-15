import assert from 'node:assert/strict'
import { existsSync } from 'node:fs'
import test from 'node:test'
import { echoLessons, echoStep, recordedContrast, soundLessons } from '../src/advanced-sounds-data.js'
import { pronunciationCue } from '../src/pronunciation-feedback.js'

function recorded(path) {
  assert.ok(existsSync(new URL('../public' + path, import.meta.url)), path)
}

test('transfer changes the words while holding the contrast constant; fallback is entirely bundled', () => {
  assert.equal(new Set(soundLessons.map(item => item.id)).size, soundLessons.length)
  for (const { phones, rounds } of soundLessons) {
    assert.equal(new Set(phones).size, 2)
    for (const phone of phones) {
      assert.ok(pronunciationCue(phone, 'en') && pronunciationCue(phone, 'vi'))
    }
    assert.ok(rounds.length >= 2)
    const words = rounds.flatMap(frame => frame.words)
    assert.equal(new Set(words.map(w => w.toLowerCase())).size, rounds.length * 2)
    assert.equal(new Set(rounds.map(frame => frame.before + ':' + frame.after)).size, rounds.length)
  }
  assert.deepEqual(soundLessons[0].rounds.map(frame => frame.words), [['ship','sheep'], ['sit','seat'], ['fit','feet']])
  for (const frame of recordedContrast.rounds) {
    for (const word of frame.words) recorded('/audio/words/' + word + '.mp3')
  }
})

test('each echo lesson has distinct chunks, one continuous shadow model and a new unvoiced solo task', () => {
  assert.equal(new Set(echoLessons.map(item => item.id)).size, echoLessons.length)
  assert.ok(echoLessons.some(lesson => lesson.audio))
  for (const lesson of echoLessons) {
    const n = lesson.chunks.length
    assert.ok(n >= 2)
    assert.equal(new Set(lesson.chunks).size, n)
    const all = Array.from({ length: n + 2 }, (_, i) => echoStep(lesson, i))
    const shadow = all[n]
    const solo = all[n + 1]
    assert.equal(shadow.mode, 'shadow')
    assert.equal(shadow.text, lesson.chunks.join(' '))
    assert.equal(solo.mode, 'solo')
    assert.ok(!solo.url)
    assert.ok(!shadow.text.includes(solo.text))
    assert.ok(Boolean(solo.stress) === Boolean(shadow.stress))
    assert.ok(Boolean(solo.pause) === Boolean(shadow.pause))
    for (const [i, item] of all.entries()) {
      if (i < n) assert.equal(item.mode, 'echo')
      if (item.stress) {
        assert.ok(!item.pause)
        assert.ok(item.text.split(/[^A-Za-z]+/).includes(item.stress), item.stress)
      } else if (item.pause) assert.ok(item.text.includes(item.pause))
      else assert.equal(item.mode, 'echo')
      if (lesson.audio && i <= n) recorded(item.url)
    }
  }
})
