import assert from 'node:assert/strict'
import { statSync } from 'node:fs'
import test from 'node:test'
import { compareMicro, gapsFor, gistClips, microClips } from '../src/advanced-listening-data.js'

test('recordings stay bundled, short dictations and transfer stories never overlap', () => {
  assert.ok(microClips.length >= 6)
  assert.ok(gistClips.length >= 2)
  const all = [...microClips, ...gistClips]
  assert.equal(new Set(all.map(c => c.url)).size, all.length)
  for (const clip of all) {
    assert.match(clip.url, /^\/audio\/(?:reading|dictation)\/[\w-]+\.mp3$/)
    assert.ok(statSync(new URL('../public' + clip.url, import.meta.url)).size > 1000)
    assert.ok(clip.text)
  }
  for (const clip of microClips) {
    assert.ok(clip.duration >= 5 && clip.duration <= 10)
    assert.ok(clip.text.includes(clip.phrase), clip.phrase)
    assert.ok(clip.meaning.vi && clip.meaning.en)
    assert.ok(!gistClips.some(s => s.text.includes(clip.text)))
    assert.equal(compareMicro(clip, clip.text.toUpperCase().replace(/[.,?!']/g, '')).score, 100)
  }
})

test('accepts natural written variants but keeps changes of meaning', () => {
  const variants = [
    [1, "It’s not my fault"],
    [1, 'It is not my fault'],
    [1, "It isn't my fault"],
  ]
  for (const [i, spelling] of variants) {
    const clip = microClips[i]
    assert.equal(compareMicro(clip, clip.text.replace("It's not my fault", spelling)).score, 100)
  }
  const search = microClips.find(c => c.text.includes('gatekeepers'))
  assert.equal(compareMicro(search, 'What brings you to the land of the gate keepers? Um, I am searching for someone.').score, 100)
  const speaker = microClips.find(c => c.text.includes("don't"))
  assert.equal(compareMicro(speaker, speaker.text.replace("don't", 'do not')).score, 100)
  assert.ok(compareMicro(speaker, speaker.text.replace("don't", 'do')).score < 100)
  assert.ok(compareMicro(microClips[0], '').score === 0)
})

test('one reason per missed phrase; leading, trailing and inserted words are preserved', () => {
  const clip = microClips[0]
  const typed = clip.text.replace('short agenda ', '').replace('people', 'colleagues') + ' now'
  assert.deepEqual(gapsFor(compareMicro(clip, typed).edits), [
    { expected: 'short agenda', actual: '' },
    { expected: 'people', actual: 'colleagues' },
    { expected: '', actual: 'now' },
  ])
  assert.deepEqual(gapsFor(compareMicro(clip, 'Well ' + clip.text).edits), [{ expected: '', actual: 'Well' }])
  assert.deepEqual(gapsFor(compareMicro(clip, clip.text).edits), [])
})

test('each gist and detail choice has bilingual labels, one keyed answer and an exact evidence span', () => {
  for (const clip of gistClips) {
    assert.equal(clip.questions.length, 2)
    for (const question of clip.questions) {
      assert.ok(clip.text.includes(question.evidence))
      assert.ok(Number.isInteger(question.answer) && question.choices[question.answer])
      assert.equal(question.choices.length, 3)
      for (const lang of ['vi', 'en']) {
        assert.ok(question.prompt[lang])
        const choices = question.choices.map(c => c[lang])
        assert.ok(choices.every(Boolean))
        assert.equal(new Set(choices).size, choices.length)
      }
    }
  }
})
