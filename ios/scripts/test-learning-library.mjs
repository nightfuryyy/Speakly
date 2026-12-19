import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync, readdirSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { learningCatalog, checkLearningCatalog } from './export-learning-library.mjs'

const here = fileURLToPath(new URL('../', import.meta.url))
const root = resolve(process.argv[2] || join(here, '..'))
const catalog = await learningCatalog(root)
const by = kind => catalog.decks.filter(deck => deck.kind === kind)
const artifact = join(here, 'Generated/Learning')
assert.deepEqual(readdirSync(artifact).sort(), ['library.json','manifest.json'])
const bytes = readFileSync(join(artifact,'library.json'))
const manifest = JSON.parse(readFileSync(join(artifact,'manifest.json')))
assert.ok(bytes.equals(Buffer.from(JSON.stringify(catalog) + "\n")), "Generated catalog does not match v60 export")
assert.equal(manifest.schema, catalog.schema)
assert.equal(manifest.siteSHA, catalog.siteSHA)
assert.equal(manifest.mp3, 0)
assert.deepEqual(manifest.counts, checkLearningCatalog(catalog))
assert.deepEqual(manifest.ids, catalog.decks.map(d => [d.id, d.cards.map(c => c.id)]))
assert.deepEqual(manifest.files, [{path:'library.json',bytes:bytes.length,
  sha256:createHash('sha256').update(bytes).digest('hex')}])
assert.equal(catalog.decks.length,168)
assert.equal(catalog.decks.flatMap(d=>d.cards).length,768)
assert.deepEqual(by('topic').filter(d=>d.goals.includes('work') && d.level==='B2').map(d=>d.id),
  ['topic:topic-21'])
for (const [slot, deck] of by('topic').entries()) {
  assert.deepEqual(deck.cards.map(c=>c.id),Array.from({length:8},(_,i)=>'topic:topic-'+slot+':'+i))
  assert.ok(deck.cards.every(c=>c.vi && c.ipa && c.tip.en && c.tip.vi))
  const reply = by('reply')[slot]
  assert.equal(reply.id,'reply:'+deck.id)
  assert.ok(reply.cards.every(c => c.vi && deck.cards.some(line=>line.text === c.answer)))
}
for (const deck of by('reading')) {
  assert.ok(deck.cards.at(-1).answer && deck.cards.at(-1).phrase)
  assert.ok(deck.cards.slice(0,-1).every(c=>c.tip.en && c.tip.vi && !c.answer && c.targetSounds.length))
  assert.equal(deck.cards.at(-1).targetSounds, undefined)
}
const {studyLessons} = await import(new URL('../../src/studyLessons.js', import.meta.url))
assert.deepEqual(by('speaking').map(d => [d.id, d.studyCategory]),
  studyLessons.map(l => ['lesson:'+l.id, l.category || 'Công việc']))
for (const deck of by('speaking')) {
  assert.ok(deck.cards[0].starter && deck.cards[0].vi)
  assert.equal(deck.cards[0].answer,deck.cards[1].text)
}
for (const deck of by('vocabulary')) {
  assert.equal(deck.cards.length,6)
  for (const c of deck.cards) {
    assert.equal(c.gap.split('_____').length,2)
    assert.equal(c.gap.replace('_____', c.phrase).toLowerCase(),c.text.toLowerCase())
    assert.ok(c.meaning && c.tip.vi && c.tip.en)
  }
}
for (const deck of by('roleplay')) {
  assert.equal(deck.cards.length,5)
  assert.ok(deck.cards.every(c=>c.answer && c.tip.vi && c.tip.en))
}
for (const deck of by('routine')) {
  assert.deepEqual(deck.cards.map(c=>c.id.slice(deck.id.length+1)),['listen','record','respond','schedule'])
  assert.ok(deck.cards[0].recall && deck.cards[1].tip && deck.cards[2].answer)
}
assert.equal(by('routine').filter(d=>d.id.includes('#')).length,60)
for (const mutate of [
  obj=>{obj.siteSHA='unknown'},
  obj=>{obj.decks[0].id=obj.decks[1].id},
  obj=>{obj.decks[1].cards[0].id=obj.decks[0].cards[0].id},
  obj=>{obj.decks[1].cards[0].text='https://example.invalid'},
  obj=>{obj.decks[0].cards[0].audio='audio.wav'},
  obj=>{obj.decks[0].cards[0].text='__speakly'},
  obj=>{obj.decks.pop()},
]) {
  const bad = structuredClone(catalog)
  mutate(bad)
  assert.throws(()=>checkLearningCatalog(bad))
}
console.log('Learning projection verified: 7 modes, 168 decks, 768 steps; no media; rejected 7 invalid catalogs.')
