// Native P7: compile only reviewed public text, credit notices and original score data.
// Eight source files byte-matched between the v60 Site and the public web commit.
// Do not follow URLs, scan arbitrary directories, or turn IDs into filesystem paths.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { lstatSync, mkdirSync, readFileSync, readdirSync, realpathSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ios = fileURLToPath(new URL('../', import.meta.url))
const web = realpathSync(process.argv[2] || resolve(ios, '..'))
const checked = {
  'src/dialogues.json': 'd19e0797862b0bbe846e5b8156defff7c5e0dc01bfdc601ee7db4c154b60ae71',
  'src/films.json': '772e6251bf81e7a72686bdc0cfbf0cde706dbeefd07f98d0f8df0de593c054d9',
  'src/modernFilms.json': '5eeb67fe4966238a73cf7b683e99180e6d9f4f0e52670ff71b2eda8da0411579',
  'src/songs.json': '3a26a15c0fdf674447e927b5a27a2a9c83f95a57662362becaba8bf93342aabd',
  'src/watchSources.js': '67d4d7c40c112b9b00925af38453b647224274f396878e01a48acb417d666dda',
  'src/songAudio.js': 'a5b7e4e92866d57b9d77b863e4c0fd53445c3c30b9883c8b3e1fdd870664578f',
  'src/dictation.js': '7a10fea668159476d5cba280a1fc09c3f7a40a9231fc5a097eb0203dc2178af2',
  'public/film-credits.txt': '72f754de84cca54de2855fcc173bbeca95dadec9a852da47f09bc7f92a2db5f6'
}
const sha = value => createHash('sha256').update(value).digest('hex')
const sources = {}
for (const [path, expected] of Object.entries(checked)) {
  const full = join(web, path)
  assert.equal(realpathSync(full), full)
  assert.ok(lstatSync(full).isFile())
  sources[path] = readFileSync(full, 'utf8')
  assert.equal(sha(sources[path]), expected, 'Review updated content: ' + path)
}
const {watchSources} = await import(pathToFileURL(join(web, 'src/watchSources.js')))
const {scoreText} = await import(pathToFileURL(join(web, 'src/dictation.js')))
const parse = name => JSON.parse(sources['src/' + name + '.json'])
const hosts = new Set(['learnenglish.britishcouncil.org','learnenglishkids.britishcouncil.org',
  'learnenglishteens.britishcouncil.org','www.newyorker.com','archive.org','studio.blender.org',
  'durian.blender.org','mango.blender.org','commons.wikimedia.org','creativecommons.org'])
function external(value) {
  const u = new URL(value)
  assert.ok(u.protocol === 'https:' && hosts.has(u.hostname) && !u.port && !u.search && !u.username && !u.password)
  return value
}
function clipID(url) {
  assert.match(url, /^\/audio\/(?:dictation|modern|films)\/[A-Za-z0-9-]+\.mp3$/)
  return url.slice(7, -4).replace('/', ':')
}
const credits = sources['public/film-credits.txt'].trim().split(/\r?\n\r?\n/)
const films = [...parse('films'), ...parse('modernFilms')].map(({title, year, source, cues}) => {
  const credit = credits.find(s => s.startsWith(title + ' (' + year + ')'))
  assert.ok(credit)
  const id = 'film:' + sha(source).slice(0, 16)
  return {id,title,year,source:external(source),credit,
    cues:cues.map(({url,text,vi,start,end,words,phrase}) => {
      assert.ok(text && vi && Number.isFinite(start) && start >= 0 && end > start)
      assert.deepEqual(words.map(w => w.word), text.split(/\s+/))
      assert.ok(phrase.length === 2 && phrase.every(Number.isInteger) &&
        phrase[0] >= 0 && phrase[0] <= phrase[1] && phrase[1] < words.length)
      return {id:clipID(url),text,vi,start,end,phrase}
    })}
})
const dialogues = parse('dialogues').map(({film, url, start, lines}) => {
  assert.ok(films[film] && lines.length >= 2 && lines.every(l => l.trim().length > 0))
  assert.equal(scoreText(lines,lines.join(' ')).score,100)
  return {id:clipID(url),filmID:films[film].id, title:films[film].title, start, lines}
})
const prompts = {
  'twinkle-star': 'Look up at the sky and make a sentence using “I wonder …”.',
  'mary-lamb': 'Change the name and animal and tell the story in one past-tense sentence.',
  'two-cups-of-tea': 'Order two coffees and ask your friend if they would like milk.',
  'garden-gate': 'Arrange to meet at the school gate at 7:30. Give directions from the first bus stop.',
  'cards-by-candlelight': 'What happened at eight last night? Who won three games in a row?',
  'would-tomorrow-work': 'Apologize for running late, explain why and suggest 3 p.m. tomorrow.'
}
const songs = parse('songs').map(({id,title,level,lines,phrases,cloze,promptVI,bpm,melody,audio}) => {
  assert.ok(prompts[id] && lines.length)
  for(const q of cloze) {
    assert.ok(lines[q.lineIndex]?.en.includes(q.answer))
    assert.equal(q.choices.filter(c => c === q.answer).length,1)
  }
  const text = list => list.map(({en,vi}) => ({en,vi}))
  const result = {id,title,level,lines:text(lines),phrases:text(phrases),promptVI,promptEN:prompts[id],
    cloze:cloze.map(({lineIndex,answer,choices})=>({lineIndex,answer,choices}))}
  if(audio) {
    result.credit = audio.credit
    result.source = external(audio.source)
    result.license = external(audio.licenseUrl)
  } else {
    assert.ok(Number.isInteger(bpm) && bpm>=60 && bpm<=180 && melody.length===lines.length)
    assert.ok(melody.every(row=>row.length>0 && row.length<=16 && row.every(p=>Number.isInteger(p)&&p>=0&&p<=100)))
    result.melody = {bpm,rows:melody}
  }
  return result
})
const watch = watchSources.map(({level,kind,source,title,situation,task,access,url})=>({
  id:'watch:'+sha(url).slice(0,16),level,kind,source,title,situation,task,access,url:external(url)
}))
const all = [films, films.flatMap(f=>f.cues), dialogues,songs,watch]
const ids = all.flat().map(item=>item.id)
assert.equal(ids.length,new Set(ids).size)
assert.deepEqual(all.map(list=>list.length),[8,78,24,6,24])
assert.equal(songs.filter(s=>s.melody).length,4)
const library = {schema:1,notice:'Required Notice: Copyright (c) 2026 QuanNDbk98',films,dialogues,songs,watch}
const body = Buffer.from(JSON.stringify(library)+'\n')
assert.ok(!/private-media|\/__speakly|[?&](token|key|signature)=|["']\/audio\//i.test(body.toString()))
const manifest = {schema:1,scope:'text-scores-and-outbound-links-only',site:'afe790a66aa61b02d1a8b12a451ece6d38711f66',
  github:'7e14a487702e16faa30a490b0cdbb3ea3c8505f1',sourceHashes:checked,ids,
  counts:{films:films.length,cues:all[1].length,dialogues:dialogues.length,songs:songs.length,watch:watch.length,recordings:0},
  files:[{path:'library.json',bytes:body.length,sha256:sha(body)}]}
const folder = resolve(ios,'Generated/Media')
mkdirSync(folder,{recursive:true})
assert.equal(realpathSync(folder),folder)
for(const f of readdirSync(folder)) assert.ok(['manifest.json','library.json'].includes(f)&&lstatSync(join(folder,f)).isFile())
writeFileSync(join(folder,'library.json'),body)
writeFileSync(join(folder,'manifest.json'),JSON.stringify(manifest)+'\n')
console.log('P7 media:',manifest.counts,manifest.files)
