import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { passages } from '../src/passages.js'
import { hasAudibleSignal, summarizeAlignment } from '../src/pronunciation-quality.js'

test('fixed reading corpus has a precomputed English target for every sentence', () => {
  const targets = JSON.parse(readFileSync(new URL('../src/pronunciation-targets.json', import.meta.url)))
  const lines = passages.flatMap(p => p.lines)
  assert.deepEqual(Object.keys(targets), lines)
  for (const line of lines) {
    assert.equal(targets[line].text, line)
    assert.equal(targets[line].lang, 'en')
    assert.ok(targets[line].words.every(word => word.syllables.length))
  }
})

test('holds silence, low model confidence and missing alignment out of feedback', () => {
  assert.equal(hasAudibleSignal(new Float32Array(16000)), false)
  assert.equal(hasAudibleSignal(new Float32Array(5000).fill(.1)), false)
  assert.equal(hasAudibleSignal(new Float32Array(16000).fill(.1)), true) // energy check alone is not VAD
  const word = { text: 'stop', start: 0, end: 1, prob: .9,
    phones: [{ ipa: 's', prob: .1, start: 0, end: .25 }, { ipa: 't', prob: .8, start: .25, end: .5 }] }
  assert.equal(summarizeAlignment({ prob: .1, words: [word] }), null)
  assert.equal(summarizeAlignment({ prob: .9, completeness: .2, words: [word] }), null)
  assert.equal(summarizeAlignment({ prob: .9, words: [{ ...word, omitted: true }] }), null)
  assert.deepEqual(summarizeAlignment({ prob: .9, words: [word] }), [{
    text: 'stop', status: 'matched', phones: [{ ipa: 's', status: 'unclear' }, { ipa: 't', status: 'matched' }],
  }])
})
