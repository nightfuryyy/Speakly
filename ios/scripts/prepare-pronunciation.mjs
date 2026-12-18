// Rebuild the reviewed, offline v60 pronunciation slice; no network, keys or learner files.
// Normal builds use the frozen public text. A maintainer can separately audit the exact
// Site checkout with --verify-source PATH. Neither command rewrites approved fixtures.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {execFileSync} from 'node:child_process'
import {readFileSync, realpathSync, existsSync, lstatSync, readdirSync, mkdirSync, writeFileSync, renameSync, mkdtempSync} from 'node:fs'
import {resolve, dirname, join, sep} from 'node:path'
import {fileURLToPath, pathToFileURL} from 'node:url'

const ios = fileURLToPath(new URL('../', import.meta.url))
const sourceSHA = 'afe790a66aa61b02d1a8b12a451ece6d38711f66'
const github = '7e14a487702e16faa30a490b0cdbb3ea3c8505f1'
const notice = 'Required Notice: Copyright (c) 2026 QuanNDbk98'
const sha = x => createHash('sha256').update(x).digest('hex')
const compact = x => Buffer.from(JSON.stringify(x) + '\n')
const json = (base, path) => JSON.parse(bytes(base, path))
function bytes(base, name) {
  const path = resolve(base, name)
  assert.ok(path.startsWith(resolve(base) + sep))
  assert.equal(realpathSync(path), path, 'Symlinks are not allowed')
  assert.ok(lstatSync(path).isFile())
  return readFileSync(path)
}
function paths(items) {
  return [...new Set(items)].sort()
}
function counts(data) {
  return {ipa: data.pairs.length, rounds: data.pairs.reduce((n, pair) => n+pair.rounds.length, 0),
    sounds: Object.keys(data.guides).length, words: data.words.length,
    ...Object.fromEntries(['stress','endings','linking','rhythm'].map(mode =>
      [mode, data.drills.filter(x => x.mode === mode).length]))}
}
export function validate(data) {
  assert.equal(data.schema, 1)
  assert.equal(data.source, sourceSHA)
  assert.equal(data.notice, notice)
  assert.deepEqual(counts(data), {ipa:26,rounds:78,sounds:37,words:130,stress:42,endings:42,linking:42,rhythm:16})
  const allIDs = [...data.pairs.map(p=>p.id), ...data.pairs.flatMap(p=>p.rounds.map(r=>r.id)),
    ...Object.values(data.guides).map(g=>g.id), ...data.words.map(w=>w.id), ...data.drills.map(d=>d.id)]
  assert.equal(paths(allIDs).length, allIDs.length)
  const excluded = new Set(('work think clothes doubt hardware analysis developer engineer journey encourage three street twelve swim sugar vision spring bridge watch throw flight word especially general safe build milk editor firewall framework server through campaign priority cousin identify successful pronunciation photography exponential hire jazz juice suit focus pizza climate silicon queue garage').split(' '))
  const files = []
  function external(link) {
    const u = new URL(link)
    assert.ok(u.protocol === 'https:' && !u.username && !u.password && !u.port)
  }
  for(const pair of data.pairs) {
    assert.equal(pair.phones.length,2)
    assert.equal(pair.rounds.length,3)
    for (const sound of pair.phones) assert.ok(data.guides[sound])
    for (const r of pair.rounds) {
      assert.equal(r.words.length,2)
      assert.notEqual(r.words[0],r.words[1])
      if (r.clips) {
        assert.deepEqual(r.clips, r.words.map(w => 'audio/words/'+w.toLowerCase()+'.mp3'))
        files.push(...r.clips)
      }
    }
  }
  for (const g of Object.values(data.guides)) {
    assert.ok(g.vi.bridge && g.en.bridge && g.phrase && g.sentence)
    if (g.clip) files.push(g.clip)
  }
  for(const w of data.words) {
    assert.equal(w.id,'word:'+w.word.toLowerCase())
    assert.ok(!excluded.has(w.word.toLowerCase()))
    external(w.source)
    external(w.evidence.url)
    assert.equal(new URL(w.source).hostname, 'dictionary.cambridge.org')
    assert.ok(w.vi.reading.wrong && w.vi.reading.closer && w.vi.fix && w.en.fix && w.syllables[w.stress])
    for(const part of ['word','phrase','sentence']) {
      const expected='audio/word-traps/'+w.word.toLowerCase()+'-'+part+'-'+sha(w[part]+'\0'+w.ipa).slice(0,12)+'.mp3'
      assert.equal(w.clips[part],expected)
      files.push(expected)
    }
  }
  for(const row of data.drills) {
    assert.equal(row.options.filter(o=>o.value===row.answer).length,1)
    assert.equal(paths(row.options.map(o=>o.value)).length,row.options.length)
    assert.ok(row.options.length>=2 && row.vi.explanation && row.en.explanation)
    if(row.source) external(row.source)
    assert.equal(row.tokens.join(' '),row.phrase)
    for (const i of [...row.hints, ...row.marked]) assert.ok(Number.isInteger(i) && i>=0 && i<row.tokens.length)
    if(row.mode==='linking') {
      assert.equal(row.join,row.answer+1)
      assert.ok(row.join>0 && row.join<row.tokens.length)
      assert.equal(row.focusText,row.tokens.slice(row.answer,row.answer+2).join(' '))
    }
    if(row.clip) files.push(row.clip)
    if(row.focusClip) files.push(row.focusClip)
  }
  assert.equal(data.drills.filter(d=>d.mode==='rhythm' && d.clip).length,12)
  const names=paths(files)
  for(const p of names) assert.match(p,/^audio\/(?:word-traps\/[a-z]+-(?:word|phrase|sentence)-[a-f0-9]{12}|words\/[a-z]+|[0-5]-[0-7])\.mp3$/)
  return {allIDs, names}
}

export async function fromSite(directory) {
  const root = realpathSync(directory)
  const git = (...args) => execFileSync('git', ['-C',root,...args],{encoding:'utf8'}).trim()
  assert.equal(git('rev-parse','HEAD'), sourceSHA)
  const modules = ['ipaPractice.js','ipaTeacherData.js','soundDrills.json','wordTrapData.js',
    'wordTraps.js','wordReadingGuide.js','wordEvidence.js','wordTrapAudio.json','soundDrillLogic.js',
    'sentenceRhythm.js','lessons.js','topicAudio.js','builtinIds.js']
  // Validate the pinned tracked modules *before* importing them.
  for (const name of modules) {
    const path = 'src/'+name
    const actual = bytes(root,path)
    const expected = execFileSync('git',['-C',root,'show',sourceSHA+':'+path],{maxBuffer:2000000})
    assert.ok(actual.equals(expected), 'Unexpected source: '+name)
  }
  const mod = name=>import(pathToFileURL(join(root,'src',name+'.js')).href)
  assert.equal(bytes(root,'NOTICE').toString().trim(),notice)
  assert.match(bytes(root,'public/licenses.txt').toString(),/Piper with en_US-lessac-medium/)
  const {builtinId} = await mod('builtinIds')
  const {contrasts,isVoiced} = await mod('ipaPractice')
  const {default:teacher} = await mod('ipaTeacherData')
  const {wordReadingGuide} = await mod('wordReadingGuide')
  const {default:traps} = await mod('wordTrapData')
  const {dictionaryUrl} = await mod('wordTraps')
  const {projectWordEvidence} = await mod('wordEvidence')
  const samples = json(root,'src/wordTrapAudio.json')
  const {drillOptions,drillMarks,referenceUrl} = await mod('soundDrillLogic')
  const {rhythm,rhythmOptions} = await mod('sentenceRhythm')
  const drillData = {...json(root,'src/soundDrills.json'), rhythm}
  const clip = text=>{
    const file='audio/words/'+text.toLowerCase().replace(/['’]/g,'')+'.mp3'
    return /^audio\/words\/[a-z]+\.mp3$/.test(file)&&existsSync(join(root,'public',file)) ? file : null
  }
  const pairs=contrasts.map(p=>({id:p.id,group:p.group,phones:p.phones,
    rounds:p.rounds.map((r,i)=>({id:p.id+':'+i,before:r.before,after:r.after,words:r.words,
      clips:r.words.every(clip)?r.words.map(clip):null}))}))
  const guides=Object.fromEntries(Object.entries(teacher).map(([sound,g])=>[sound,{
    id:builtinId('ipa',{sound}),voiced:isVoiced(sound),vi:g.vi,en:g.en,word:g.word,
    phrase:g.phrase,sentence:g.sentence,phraseVi:g.phraseVi,sentenceVi:g.sentenceVi,clip:clip(g.word)}]))
  const words=traps.map(w=>{
    const sample = samples[w.word]
    assert.equal(sample.ipa,w.ipa)
    const clips=Object.fromEntries(['word','phrase','sentence'].map(part=>{
      assert.equal(sample[part][0],w[part]);return [part,'audio/word-traps/'+sample[part][1]]
    }))
    assert.ok(dictionaryUrl(w.source))
    return {id:builtinId('word',w),word:w.word,group:w.group,workplace:!!w.workplace,ipa:w.ipa,
      syllables:w.syllables,stress:w.stress,phrase:w.phrase,sentence:w.sentence,vi:w.vi,en:w.en,
      source:dictionaryUrl(w.source),evidence:projectWordEvidence(w.evidence),clips}
  })
  const drills=['stress','endings','linking','rhythm'].flatMap(mode=>drillData[mode].map(r=>{
    const localized=lang=>r.rhythm ? rhythmOptions(r,lang) : drillOptions(r)
    const en=localized('en')
    const options=localized('vi').map(({index,label},i)=>({value:index,vi:label,en:en[i].label}))
    const marks = answered=>drillMarks(r,answered).flatMap((m,i)=>m.marked?[i]:[])
    const focusText=r.tokens?r.tokens.slice(r.answer,r.answer+2).join(' '):r.word
    const source=referenceUrl(r.source)
    if(r.source) assert.ok(source)
    return {id:r.id,mode,level:r.level,phrase:r.phrase,word:r.word,ipa:r.ipa,
      tokens:r.tokens??r.phrase.split(' '),hints:marks(false),marked:marks(true),join:r.tokens?r.answer+1:null,
      feature:r.rhythm?.feature,focusText,focusClip:r.word?clip(r.word):null,
      clip:r.clip?.slice(1),vi:r.vi,en:r.en,options,answer:r.answer,source}
  }))
  const data={schema:1,source:sourceSHA,notice,pairs,guides,words,reading:wordReadingGuide,drills}
  const {allIDs,names}=validate(data)
  const audio=names.map(path=>{
    const raw=bytes(root,'public/'+path)
    assert.ok(raw.length>512)
    return {path,bytes:raw.length,sha256:sha(raw)}
  })
  const fixture={schema:1,siteReference:sourceSHA,github,notice,license:'PolyForm-Noncommercial-1.0.0',
    audioSource:'Piper en_US-lessac-medium, public/licenses.txt',counts:counts(data),
    catalogSHA256:sha(compact(data)),ids:allIDs,audio}
  return {data,fixture}
}

export function prepare({approvedAudioRoot, destination=join(ios,'Generated/Pronunciation')}={}) {
  const pinned=json(ios,'Fixtures/pronunciation-v60.lock.json')
  const raw=bytes(ios,'Fixtures/pronunciation-v60.json')
  assert.equal(sha(raw),pinned.catalogSHA256)
  const catalog=JSON.parse(raw)
  const {allIDs,names}=validate(catalog)
  assert.deepEqual(allIDs,pinned.ids)
  assert.deepEqual(names,pinned.audio.map(a=>a.path))
  assert.equal(pinned.siteReference,sourceSHA)
  assert.equal(pinned.github,github)
  assert.deepEqual(pinned.counts,counts(catalog))
  const files=new Map()
  if(approvedAudioRoot) {
    for (const f of pinned.audio) {
      const data=bytes(approvedAudioRoot,f.path)
      assert.equal(data.length,f.bytes,f.path)
      assert.equal(sha(data),f.sha256,f.path)
      files.set(f.path,data)
    }
  }
  const metadata={schema:1,scope:approvedAudioRoot?'public-phonetics-v60':'public-phonetics-v60-device-voice',
    siteReference:sourceSHA,github,notice,license:pinned.license,audioSource:approvedAudioRoot?pinned.audioSource:null,
    counts:{...counts(catalog),mp3:files.size},ids:allIDs,files:[{path:'catalog.json',bytes:raw.length,sha256:sha(raw)},
    ...approvedAudioRoot?pinned.audio:[]]}
  files.set('catalog.json',raw)
  files.set('content-manifest.json',compact(metadata))
  if(existsSync(destination)) {
    assert.equal(realpathSync(destination),destination)
    const pathsOnDisk=readdirSync(destination,{recursive:true,withFileTypes:true})
      .filter(d=>!d.isDirectory()).map(d=>join(d.parentPath,d.name).slice(destination.length+1)).sort()
    assert.deepEqual(pathsOnDisk,[...files.keys()].sort(),'Use a clean build directory for a different audio mode')
    for(const [name,b] of files) assert.ok(bytes(destination,name).equals(b),'Changed file: '+name)
    return metadata
  }
  mkdirSync(dirname(destination),{recursive:true})
  assert.equal(realpathSync(dirname(destination)),dirname(destination))
  const stage=mkdtempSync(join(dirname(destination),'.pronunciation-'))
  for(const [path,b] of files) {
    mkdirSync(dirname(join(stage,path)),{recursive:true})
    writeFileSync(join(stage,path),b,{flag:'wx'})
  }
  renameSync(stage,destination)
  return metadata
}
if (process.argv[1]===fileURLToPath(import.meta.url)) {
  const [flag,arg,...extra]=process.argv.slice(2)
  assert.ok(flag && arg && !extra.length || flag==='--device-voice' && !arg,
    'Use --device-voice, --approved-audio PUBLIC_ROOT or --verify-source SITE_CHECKOUT')
  if(flag==='--verify-source') {
    const {data,fixture}=await fromSite(arg)
    assert.deepEqual(fixture,json(ios,'Fixtures/pronunciation-v60.lock.json'))
    assert.ok(compact(data).equals(bytes(ios,'Fixtures/pronunciation-v60.json')))
    console.log('Verified exact v60 data, IDs, mappings and hash-pinned media:',fixture.counts)
  } else {
    assert.ok(['--approved-audio','--device-voice'].includes(flag))
    if(flag==='--device-voice') assert.ok(!arg)
    const out=prepare({approvedAudioRoot:arg?resolve(arg):undefined})
    console.log(out.scope,out.counts)
  }
}
