import test from 'node:test'
import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import data from '../src/workVocabularyData.json' with { type: 'json' }
import { workTopics, splitExample, sameExpression } from '../src/workVocabulary.js'

test('each topic has usable bilingual cards with one unambiguous cloze', () => {
  assert.deepEqual(Object.keys(workTopics), ['intro', 'interview', 'dev', 'data', 'leader', 'pm', 'tasks'])
  assert.ok(Object.keys(workTopics).every(topic => data.some(row => row.topic === topic)))
  assert.equal(new Set(data.map(row => row.id)).size, data.length)
  assert.equal(new Set(data.map(row => row.term.toLowerCase())).size, data.length)
  for (const row of data) {
    assert.ok(Object.hasOwn(workTopics, row.topic))
    assert.match(row.level, /^B[12]$/)
    for (const key of ['term','example','meaningVi','exampleVi','noteEn','noteVi']) {
      assert.ok(row[key].trim().length > 0)
      assert.doesNotMatch(row[key], /https?:|drive[.]google|[<>]/i)
    }
    const [before, target, after] = splitExample(row)
    assert.equal(before + target + after, row.example)
    assert.ok(sameExpression(target, row.term))
    assert.ok(!before.toLowerCase().includes(row.term.toLowerCase()))
    assert.ok(!after.toLowerCase().includes(row.term.toLowerCase()))
  }
  for (const role of ['Product Manager', 'Project Manager']) {
    assert.ok(data.some(row => row.topic === 'pm' && row.noteVi.includes(role)))
  }
})
test('recall accepts typographic apostrophes and casing, rejects missing parts and ambiguous cards', () => {
  assert.equal(sameExpression('  I’M   based IN. ', "I'm based in"), true)
  assert.equal(sameExpression('weigh the trade‑offs', 'weigh the trade-offs'), true)
  assert.equal(sameExpression('   ', 'close the loop'), false)
  assert.equal(sameExpression('close loop', 'close the loop'), false)
  assert.equal(splitExample({ term: 'word', example: 'Word by word.' }), null)
  assert.equal(splitExample({ term: 'item', example: 'No match.' }), null)
})
test('the public shelf is on demand and independent of private/auth transport', async () => {
  const source = await readFile(new URL('../src/Library.jsx', import.meta.url), 'utf8')
  assert.match(source, /vocabularyOpen && <WorkVocabulary/)
  assert.doesNotMatch(source, /PrivateTextShelf|private-text|privateLessons/)
  const panel = await readFile(new URL('../src/WorkVocabulary.jsx', import.meta.url), 'utf8')
  assert.doesNotMatch(panel, /fetch\(|api[_-]?key|localStorage|sessionStorage|private-audio|private-text/i)
})
