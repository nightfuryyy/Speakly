// Standalone: node ios/scripts/review-wire.mjs (web fixtures only).
// Full CI proof: bash ios/scripts/check-review-contract.sh on the pinned macOS runner.
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve, join } from 'node:path'
import { pathToFileURL } from 'node:url'

const web = process.env.SPEAKLY_WEB_SOURCE_ROOT
  ? pathToFileURL(resolve(process.env.SPEAKLY_WEB_SOURCE_ROOT) + '/')
  : new URL('../../', import.meta.url)
const { backupKeys, readBackup, exportBackup, restoreBackup, isValidGroup, sentence } =
  await import(new URL('src/backup.js', web))
const { validProgress, progressGroups } = await import(new URL('src/progress.js', web))
const { topics } = await import(new URL('src/lessons.js', web))
const { starterExamples } = await import(new URL('src/studyLessons.js', web))
const fixture = JSON.parse(readFileSync(new URL('../Fixtures/review-web.json', import.meta.url), 'utf8'))
const restore = (doc, includeProfile = false) =>
  Object.fromEntries(readBackup(JSON.stringify(doc), { includeProfile }))
const webData = structuredClone(fixture.data)
const profile = 'speakly-interview-profile'
const plainData = structuredClone(webData)
delete plainData[profile]
webData[profile].remember = true
assert.deepEqual(new Set(Object.keys(webData)), new Set(backupKeys))
assert.deepEqual(restore(fixture), plainData)
assert.deepEqual(restore(fixture, true), webData)
assert.deepEqual(restore({ ...fixture, data: { ...fixture.data, 'unknown-client-pref': 42 } }), plainData)
assert.equal(topics.length, 22, 'Review sentence validation requires an updated topic ID contract')
assert.ok(topics.every(topic => topic.lines.length === 8))
assert.equal(starterExamples.length, 28)
assert.equal(sentence('21-7'), true)
assert.equal(sentence('22-0'), false)
assert.equal(sentence('topic:remote-7:19'), true)
assert.equal(sentence('topic:remote-7:019'), false)
assert.equal(progressGroups.length, 7)
assert.equal(validProgress(plainData), false)
assert.equal(validProgress(Object.fromEntries(progressGroups.map(key => [key, plainData[key]]))), true)
assert.equal(isValidGroup('speakly-dictation', [{ score: 99, dialogue: 1 }]), false)
assert.equal(isValidGroup('speakly-rate', true), false)
assert.equal(isValidGroup('speakly-five-minute', { active: null, reviews: {} }), true)
assert.equal(isValidGroup('speakly-review', { '0-0': { days: 181, dueAt: 0 } }), false)
assert.equal(isValidGroup('speakly-flashcards', { cards: [], schedule: { x: { days: 121, dueAt: 0 } } }), false)
assert.equal(isValidGroup('speakly-library-filters', { type: 'audio', transcript: '' }), false)

const nativeExpected = {
  'speakly-rate': 1.25,
  'speakly-stars': ['0-0', 'topic:remote-7:19'],
  'speakly-review': { '0-0': { days: 1, dueAt: 1_700_086_400_000 } },
  'speakly-flashcards': {
    cards: [{ id: 'one', front: 'How much?', back: 'Bao nhiêu?', example: '', source: '' }],
    schedule: { one: { days: 3, dueAt: 1_700_259_200_000 } },
  },
}

// Only synthetic, in-memory data. `readBackup` discards unknown groups, so compare before AND after.
function throughWeb(document) {
  assert.deepEqual(document.data, nativeExpected)
  const restored = restore(document)
  assert.deepEqual(restored, nativeExpected)
  const memory = new Map()
  const original = Object.getOwnPropertyDescriptor(globalThis, 'localStorage')
  Object.defineProperty(globalThis, 'localStorage', {
    configurable: true,
    value: {
      getItem: key => memory.get(key) ?? null,
      setItem: (key, value) => memory.set(key, value),
      removeItem: key => memory.delete(key),
    },
  })
  try {
    restoreBackup(Object.entries(restored))
    const { skipped, ...returned } = exportBackup()
    assert.deepEqual(skipped, [])
    assert.deepEqual(returned.data, nativeExpected)
    return returned
  } finally {
    if (original) Object.defineProperty(globalThis, 'localStorage', original)
    else delete globalThis.localStorage
  }
}
throughWeb({ format: 'speakly-backup-1', data: nativeExpected })
const proof = process.env.SPEAKLY_REVIEW_PROOF
if (proof) {
  const read = name => JSON.parse(readFileSync(join(proof, name + '.json'), 'utf8'))
  for (const [name, expected] of [['filtered', plainData], ['profile', webData]]) {
    const actual = read(name)
    assert.equal(actual.format, 'speakly-backup-1')
    assert.ok(Number.isFinite(Date.parse(actual.exportedAt)))
    assert.deepEqual(actual.data, expected)
    assert.deepEqual(restore(actual, true), expected)
  }
  assert.deepEqual(read('cards'), { format: 'speakly-cards-1', ...webData['speakly-flashcards'] })
  writeFileSync(join(proof, 'web-return.json'), JSON.stringify(throughWeb(read('native'))))
  console.log('Swift documents match all web data and grouping rules; return fixture written.')
} else {
  console.log('Web-only contract checks passed. Run check-review-contract.sh for the Swift comparison.')
}
