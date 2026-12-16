import assert from 'node:assert/strict'
import test from 'node:test'
import words from '../src/wordTrapData.js'
import { dictionaryUrl, selectTraps, trapGroups } from '../src/wordTraps.js'

test('tricky words have a complete US model, bilingual coaching and matching beats', () => {
  assert.ok(words.length >= 100)
  assert.equal(new Set(words.map(x => x.word.toLowerCase())).size, words.length)
  assert.equal(words[0].word, 'restaurant')
  assert.match(words[0].vi.trap, /res-tau-rừn/)
  assert.equal(words[0].stress, 0)
  for (const row of words) {
    assert.ok(Object.hasOwn(trapGroups, row.group) && row.group !== 'workplace', row.word)
    assert.equal(dictionaryUrl(row.source), row.source, row.word)
    assert.ok(Number.isInteger(row.stress) && row.stress >= 0 && row.stress < row.syllables.length, row.word)
    assert.equal(row.syllables.join(''), row.ipa.replace(/[ˈˌ.]/g, ''), row.word)
    for (const model of [row.en, row.vi]) {
      for (const key of ['meaning', 'trap', 'fix', 'check']) assert.ok(model[key]?.trim(), row.word)
    }
    for (const key of ['phrase', 'sentence']) assert.ok(row[key]?.trim() && row.vi[key]?.trim(), row.word)
  }
})

test('finds exact spelling, Vietnamese without diacritics, combined words and work topics', () => {
  assert.equal(selectTraps(words, ' RESTAURANT ', '')[0].word, 'restaurant')
  assert.equal(selectTraps(words, 'thoai mai', '')[0].word, 'comfortable')
  assert.equal(selectTraps(words, 'NHÀ hàng res', '')[0].word, 'restaurant')
  assert.deepEqual(selectTraps(words, 'abcxyznotaword', ''), [])
  assert.deepEqual(selectTraps(words, 'restaurant', 'silent'), [])
  for (const group of Object.keys(trapGroups)) {
    const expected = words.filter(w => group === 'workplace' ? w.workplace : w.group === group)
    assert.ok(expected.length > 0)
    assert.deepEqual(selectTraps(words, '', group), expected)
  }
})

test('dictionary navigation rejects non-reference URLs', () => {
  const valid = 'https://dictionary.cambridge.org/us/pronunciation/english/restaurant'
  assert.equal(dictionaryUrl(valid), valid)
  for (const url of [null, 'javascript:alert(1)', '/path', valid + '?key=value', valid + '#abc',
    valid.replace('https:', 'http:'), valid.replace('org/', 'org.example/'), valid.replace('//', '//user@'),
    valid.replace('pronunciation', 'media')]) assert.equal(dictionaryUrl(url), null)
})
