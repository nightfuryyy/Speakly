import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { drillOptions, referenceUrl } from '../src/soundDrillLogic.js'

const drills = JSON.parse(readFileSync(new URL('../src/soundDrills.json', import.meta.url), 'utf8'))

test('each skill has 12 bilingual rounds, unique choices and a valid answer and reference', () => {
  const ids = new Set()
  for (const skill of ['stress', 'endings', 'linking']) {
    const rounds = drills[skill]
    assert.equal(rounds.length, 12)
    for (const row of rounds) {
      assert.equal(ids.has(row.id), false, row.id)
      ids.add(row.id)
      const choices = drillOptions(row)
      assert.ok(choices.length >= 2)
      assert.equal(new Set(choices.map(option => option.label)).size, choices.length, row.id)
      assert.equal(choices.filter(option => option.index === row.answer).length, 1, row.id)
      assert.equal(referenceUrl(row.source), row.source)
      assert.ok(row.phrase.trim() && !row.phrase.includes('‿'))
      for (const lang of ['en', 'vi']) assert.ok(row[lang].focus.trim() && row[lang].explanation.trim())
    }
  }
})

test('stress marks, final sounds and boundary positions agree with the models', () => {
  for (const row of drills.stress) {
    const [before] = row.ipa.split('ˈ')
    assert.equal(before.replace(/[.ˌ]/g, ''), row.syllables.slice(0, row.answer).join(''), row.id)
    assert.equal(row.ipa.replace(/[.ˌˈ]/g, ''), row.syllables.join(''), row.id)
  }
  for (const row of drills.endings) assert.ok(row.ipa.endsWith(row.choices[row.answer]), row.id)
  for (const row of drills.linking) {
    assert.equal(row.tokens.join(' '), row.phrase)
    assert.ok(row.vi.meaning && row.vi.drill && row.en.drill)
    for (const { index, label } of drillOptions(row)) {
      assert.ok(index >= 0 && index < row.tokens.length - 1)
      assert.ok(label.includes('‿'))
    }
  }
  const hold = drills.linking.find(item => item.id === 'link-hold-on')
  assert.deepEqual(drillOptions(hold).find(x => x.index === hold.answer), { index: 2, label: 'hold‿on' })
  assert.equal(referenceUrl('https://opentextbooks.rug.nl.example/path'), null)
  assert.equal(referenceUrl('javascript:alert(1)'), null)
})
