// Public text only. Never walk directories, read environment variables or copy arbitrary media.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { lstatSync, mkdirSync, readFileSync, realpathSync, renameSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
const script = fileURLToPath(import.meta.url)
const here = resolve(dirname(script), '..')
const digest = b => createHash('sha256').update(b).digest('hex')
const bytes = data => Buffer.from(JSON.stringify(data) + '\n')
const version = 'afe790a66aa61b02d1a8b12a451ece6d38711f66'
const supplementalHash = 'f48d872d5c4b5a1d057c4bcb0cd9a4686fed6891d221f9f9c5db00a5387b350d'
const read = file => {
  assert.equal(realpathSync(file), resolve(file))
  assert.ok(lstatSync(file).isFile())
  return readFileSync(file)
}
const examples = {
  cafe: ['Could I get an iced latte, please?', 'Do you have oat milk?', 'To go, please.',
    'No, thank you. Just the latte.', 'Please put it under Sam.'],
  travel: ['I need to get to London.', 'By nine tomorrow morning.', 'Yes, a window seat is fine.',
    'Yes, I checked one suitcase.', 'Could you email it to me, please?'],
  work: ['The first draft is ready.', 'We’re still waiting for the sales figures.',
    'Could you follow up with the sales team?', 'We can finish the slides by Friday.',
    'How about Thursday morning?'],
}
const bilingual = (vi, en) => {
  for (const t of [vi, en]) assert.ok(typeof t === 'string' && t.trim().length > 0)
  return {vi, en}
}
export async function learningCatalog(root = resolve(here, '..')) {
  const extraBytes = read(join(here,'Fixtures/OfflineLibrary/site-public-v60.json'))
  assert.equal(digest(extraBytes), supplementalHash, 'Review v60 text fixture changes before export')
  const extra = JSON.parse(extraBytes)
  assert.equal(extra.siteSHA, version)
  const src = name => join(root, 'src', name)
  for (const name of ['lessons.js', 'lessons-en.json', 'studyLessons.js', 'passages.js',
    'situations.js', 'fiveMinuteStore.js', 'Roleplay.jsx']) {
    assert.equal(digest(read(src(name))), extra.files[name], name + ': source changed; recheck Site parity')
  }
  const load = name => import(pathToFileURL(src(name)).href)
  const {topics} = await load('lessons.js')
  const {builtinId} = await load('builtinIds.js')
  const targetBytes = read(src('pronunciation-targets.json'))
  assert.equal(digest(targetBytes), '962d3cf782b41c01d116336136d447cf22c254b07e6f1d41342c62c5ad457409', 'Review pronunciation target changes before export')
  const targets = JSON.parse(targetBytes)
  function referenceSounds(line) {
    const ref = targets[line]
    assert.ok(ref && ref.text === line && ref.lang === 'en')
    return ref.words.map(w => ({word:w.text, sounds:w.syllables.flatMap(s=>s.phones.map(p=>p.ipa))}))
  }
  const {passages, readingCheck} = await load('passages.js')
  const {studyLessons, studySupport, roleplayPresets} = await load('studyLessons.js')
  const {routinePrompts} = await load('fiveMinuteStore.js')
  const translations = {...JSON.parse(read(src('ui-en.json'))), ...JSON.parse(read(src('lessons-en.json')))}
  const label = vi => bilingual(vi, translations[vi])
  const decks = []
  function add(kind,id,title,level,cards,goals=[],metadata={}) {
    decks.push({kind,id,title,level,cards,goals,...metadata})
  }
  function card(id,text,fields={}) { return {id,text,...fields} }
  const cafe = JSON.parse(read(join(root,'ios/Fixtures/cafe-a1.json')))
  assert.equal(cafe.siteReference,version)
  for (const [i,t] of topics.entries()) {
    const id = builtinId('topic', t, i)
    assert.ok(!t.progressId && id === 'topic:topic-'+i && t.lines.length === 8,
      'Web topic key contract changed')
    const goals = extra.goals.filter(g=>g.names.includes(t.name)).map(g=>g.id)
    assert.ok(goals.length)
    add('topic',id,label(t.name),t.level,t.lines.map((row,n)=>{
      const [text,ipa,vi,tip] = row
      const line = id + ':' + n
      if (!i) {
        assert.equal(cafe.lines[n][0],line)
        assert.equal(cafe.lines[n][1],digest(JSON.stringify(row)))
      }
      return card(line,text,{ipa,vi,tip:label(tip)})
    }),goals)
    add('reply','reply:'+id,label(t.name),t.level,t.questions.map((q,n)=>
      card(id+':q'+n,q.en,{vi:q.vi,answer:t.lines[q.hint][0]})),goals)
  }
  for (const [i,p] of passages.entries()) {
    const id = builtinId('passage',p,i)
    const check = readingCheck(p,i)
    add('reading',id,label(p.title),p.level,[
      ...p.lines.map((line,n)=>card(id+':'+n,line,{tip:label(p.tip),targetSounds:referenceSounds(line)})),
      card(id+':check',check.question,{answer:check.answer, phrase:check.phrase,
        meaning:check.meaning, tip:label(check.task)})])
  }
  for (const [i,l] of studyLessons.entries()) {
    const id = builtinId('lesson',l,i)
    const support = studySupport(l,i)
    add('speaking',id,label(l.title),l.level || 'B1',[
      card(id+':ask',l.question,{vi:support.question,starter:support.starter,answer:l.text}),
      card(id+':model',l.text,{vi:support.text,tip:label(l.tip),phrase:l.phrase,meaning:l.meaning})], [], {studyCategory:l.category || 'Công việc'})
  }
  for (const [topic,titles] of Object.entries(extra.workTopics)) {
    const rows=extra.vocabulary.filter(v=>v.topic===topic)
    assert.equal(rows.length,6)
    add('vocabulary','vocabulary:'+topic,bilingual(...titles),null,rows.map(v=>{
      const lower=v.example.toLowerCase()
      const needle=v.term.toLowerCase()
      const start=lower.indexOf(needle)
      assert.ok(start>=0 && lower.indexOf(needle,start+1)===-1)
      return card('vocabulary:'+v.id,v.example,{level:v.level,vi:v.exampleVi,tip:bilingual(v.noteVi,v.noteEn),
        phrase:v.term,meaning:v.meaningVi,gap:v.example.slice(0,start)+'_____'+v.example.slice(start+v.term.length)})
    }))
  }
  for (const p of roleplayPresets) {
    const id='roleplay:'+p.id
    assert.equal(p.prompts.length,examples[p.id].length)
    add('roleplay',id,label(p.title),null,p.prompts.map((question,n)=>
      card(id+':'+n,question,{answer:examples[p.id][n],tip:bilingual(p.summary,p.goal)})))
  }
  for (const p of routinePrompts(studyLessons)) {
    const id='routine:'+p.id
    const focus=p.line.toLowerCase().includes(p.phrase.toLowerCase())
    const tip=focus?label(p.tip):bilingual('Tách một cụm ngắn rồi đọc lại cả câu.', 'Repeat a short phrase, then say the whole sentence.')
    add('routine',id,label(p.title),p.level || 'B1',[
      card(id+':listen',p.text,{recall:p.recall||p.question}),
      card(id+':record',p.line,{tip}),
      card(id+':respond',p.question,{goal:p.goal,starter:p.starter,answer:p.answer||p.text}),
      card(id+':schedule',p.question)])
  }
  const catalog={schema:1,siteSHA:version,decks}
  checkLearningCatalog(catalog)
  return catalog
}
export function checkLearningCatalog(catalog) {
  assert.equal(catalog.schema,1)
  assert.equal(catalog.siteSHA,version)
  const counts={topic:[22,176],reply:[22,104],reading:[16,87],speaking:[24,48],
    vocabulary:[7,42],roleplay:[3,15],routine:[74,296]}
  const ids=new Set()
  const unique=id=>{assert.match(id,/^[a-z0-9#:-]+$/);assert.ok(!ids.has(id),id);ids.add(id)}
  for(const [kind,expected] of Object.entries(counts)){
    const rows=catalog.decks.filter(d=>d.kind===kind)
    assert.deepEqual([rows.length,rows.flatMap(d=>d.cards).length],expected,kind)
  }
  for(const d of catalog.decks){
    unique(d.id)
    assert.ok(Object.hasOwn(counts,d.kind)&&d.cards.length)
    assert.ok(d.level===null||/^[AB][12]$/.test(d.level))
    for(const c of d.cards){
      unique(c.id)
      if (c.targetSounds !== undefined) {
        assert.ok(d.kind==='reading' && !c.answer && Array.isArray(c.targetSounds) && c.targetSounds.length<=100)
        assert.ok(c.targetSounds.every(w=>typeof w.word==='string' && w.word.length>0 && w.word.length<=80 &&
          Array.isArray(w.sounds) && w.sounds.length>0 && w.sounds.length<=40 &&
          w.sounds.every(p=>typeof p==='string' && p.length>0 && p.length<=12)))
      }
      assert.ok(c.text.trim().length>0)
      for(const k of Object.keys(c)) assert.ok(['id','text','vi','tip','ipa','phrase','meaning','gap','level','answer','starter','goal','recall','targetSounds'].includes(k))
    }
  }
  assert.doesNotMatch(JSON.stringify(catalog),/https?:\/\/|data:audio|private-media|__speakly|\.mp3\b|api[_-]?key|Bearer /i)
  return counts
}
export async function exportLearning(root, destination=join(here,'Generated/Learning')){
  const catalog=await learningCatalog(root)
  const bytesOut=bytes(catalog)
  const subset=JSON.parse(read(join(root,'ios/Fixtures/cafe-a1.json')))
  const manifest={schema:1,siteSHA:version,github:subset.github,scope:'public-learning-text',
    notice:subset.notice,license:subset.license,mp3:0,
    counts:checkLearningCatalog(catalog),
    ids:catalog.decks.map(d=>[d.id,d.cards.map(c=>c.id)]),
    files:[{path:'library.json',bytes:bytesOut.length,sha256:digest(bytesOut)}]}
  mkdirSync(destination,{recursive:true})
  assert.equal(realpathSync(destination),resolve(destination))
  for(const [name,value] of [['library.json',bytesOut],['manifest.json',bytes(manifest)]]){
    const path=join(destination,name)
    writeFileSync(path+'.new',value,{flag:'wx'})
    renameSync(path+'.new',path)
  }
  return manifest
}
if (script===resolve(process.argv[1] || '.')) {
  const result=await exportLearning(resolve(process.argv[2] || join(here,'..')))
  console.log('Speakly iOS public learning:',result.counts,result.files[0])
}
