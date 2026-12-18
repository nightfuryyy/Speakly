import assert from 'node:assert/strict'
import { test } from 'node:test'
import { mkdtempSync, mkdirSync, readdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { prepare, validate } from './prepare-pronunciation.mjs'

const bytes = readFileSync(new URL('../Fixtures/pronunciation-v60.json', import.meta.url))
const lock = JSON.parse(readFileSync(new URL('../Fixtures/pronunciation-v60.lock.json', import.meta.url)))
const data = JSON.parse(bytes)
const temp = t => {
  const dir = mkdtempSync(join(realpathSync(tmpdir()), 'speakly-phonetics-'))
  t.after(() => rmSync(dir, {recursive:true, force:true}))
  return dir
}

test('v60: stable IDs, every prompt and its sound/meaning/guide are present', () => {
  const { allIDs, names } = validate(data)
  assert.deepEqual(allIDs, lock.ids)
  assert.deepEqual(names, lock.audio.map(a=>a.path))
  assert.equal(names.length, 413)
  assert.equal(allIDs.length, 413)
  assert.equal(data.words.filter(x=>x.workplace).length, 28)
  assert.equal(data.words.find(x=>x.word==='Wednesday').vi.reading.wrong, 'WED-nes-đêi')
  for(const row of data.words) {
    assert.ok(row.vi.phrase && row.vi.sentence)
    assert.equal(new URL(row.source).hostname, 'dictionary.cambridge.org')
    for (const item of [row.vi,row.en]) assert.ok(item.trap && item.fix && item.check && item.meaning)
  }
  for(const g of Object.values(data.guides)) {
    for (const coach of [g.vi,g.en]) {
      for (const k of ['name','mouth','tongue','air','cue','bridge','check','mistake']) assert.ok(coach[k])
    }
  }
  for(const r of data.drills) {
    assert.ok(r.vi.focus && r.en.focus)
    assert.equal(r.tokens.join(' '), r.phrase)
    assert.ok(r.hints.concat(r.marked).every(i=>i>=0 && i<r.tokens.length))
    assert.ok(r.options.every(o=>!!o.vi && !!o.en))
  }
  const link=data.drills.find(r=>r.id==='link-see-it')
  assert.deepEqual(link.options.map(o=>o.value),[2,6])
  assert.equal(link.answer,6)
  assert.equal(link.join,7)
  assert.equal(link.focusText,'see it')
})

test('v60: refuse duplicate IDs, excluded entries, broken links and swapped clips', () => {
  for (const mutate of [
    c=>{c.words[0].id=c.words[1].id},
    c=>{c.words[0].id='word:think'; c.words[0].word='think'},
    c=>{c.words[0].clips.word=c.words[0].clips.sentence},
    c=>{c.words[0].source='http://invalid.example'},
    c=>{c.pairs[0].rounds[0].clips=['audio/words/a.mp3','audio/words/b.mp3']},
    c=>{c.drills[0].answer=999},
    c=>{c.drills[0].hints=[-1]},
    c=>{c.drills.find(d=>d.mode==='linking').join=999},
    c=>{c.guides['ɪ'].clip='audio/../private.mp3'},
  ]) {
    const copy=structuredClone(data)
    mutate(copy)
    assert.throws(()=>validate(copy))
  }
})

test('device voice: clean build, repeatable bytes and no implicit MP3', t => {
  const destination=join(temp(t),'Pronunciation')
  const first=prepare({destination})
  assert.deepEqual(prepare({destination}),first)
  assert.deepEqual(readdirSync(destination).sort(),['catalog.json','content-manifest.json'])
  assert.ok(bytes.equals(readFileSync(join(destination,'catalog.json'))))
  assert.equal(first.counts.mp3,0)
  assert.equal(first.files.length,1)
  assert.equal(first.files[0].sha256,lock.catalogSHA256)
  writeFileSync(join(destination,'catalog.json'),'{}')
  assert.throws(()=>prepare({destination}))
})

test('unapproved or mismatched audio never ships', t => {
  const base=temp(t)
  const destination=join(base,'Pronunciation')
  const approvedAudioRoot=join(base,'public')
  const wrong=lock.audio[0]
  mkdirSync(join(approvedAudioRoot,'audio'),{recursive:true})
  writeFileSync(join(approvedAudioRoot,wrong.path),Buffer.alloc(wrong.bytes))
  assert.throws(()=>prepare({approvedAudioRoot,destination}))
  assert.deepEqual(readdirSync(base),['public'])
})
