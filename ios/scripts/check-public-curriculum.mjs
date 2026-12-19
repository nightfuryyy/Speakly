import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { mkdirSync, readFileSync, realpathSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import vm from 'node:vm'

// The older GitHub web bundle has nine kinds. v60 has six more. Verify the
// same pure request and cursor definitions against v60 via the optional root.
const root = resolve(process.argv[2] || fileURLToPath(new URL('../../', import.meta.url)))
const load = path => readFileSync(resolve(root,path),'utf8')
const digest = value => createHash('sha256').update(value).digest('hex')
const kinds = ['topic','film','dialogue','song','lesson','situation','passage','interview',
               'watch','ipa','word','vocabulary','stress','endings','linking']
function definition(path,name,sha256,context) {
  const body = load(path).match(new RegExp('^(?:export )?(?:async )?function '+name+'\\([\\s\\S]*?^}\\n','m'))?.[0]
  assert.ok(body)
  assert.equal(digest(body),sha256)
  return vm.runInNewContext('('+body.replace(/^export /,'')+')',context,{timeout:100})
}
const validId = definition('src/contentContract.js','validId',
  'f04f2edfd5325917b3e8f8211d2a544fc020d4785f8ab83adc8c7bf31931edae',{})
const cursor = definition('worker/content.js','cursor',
  'b59c83004f2a273bffca09531699dd652da2ac1c6e387bef9729712ea0057299',{validId,kinds})
let request, page
const requestPage = definition('src/content.js','requestPage',
  '624418a84712ba3f528fce1a82d9a2ccacc9d7340f6e30032fb87ee85dc13854',{
    URLSearchParams,
    fetch(path, options) {
      request = {path,options}
      return {ok:true,headers:{get:()=> 'application/json; charset=utf-8'},json:async()=>page}
    }
  })
for (const kind of kinds) {
  const id = kind + ':abc-0_1'
  const next = '4294967295:' + id
  assert.ok(validId(kind,id))
  assert.equal(cursor(kind,null).length,0)
  assert.equal(cursor(kind,next)[2],id)
  for (const bad of ['01:'+id,'-1:'+id,'4294967296:'+id,'0:other:x','0:'+id+'!','0:'+id+'/..']) {
    assert.throws(()=>cursor(kind,bad))
  }
  page = {kind,items:[],skipped:1,next}
  assert.equal((await requestPage(kind)).next,next)
  assert.equal(request.path,'/__speakly/content?kind='+kind)
  assert.equal(request.options.method,'GET')
  assert.equal(request.options.redirect,'error')
  await assert.rejects(()=>requestPage(kind,next), /invalid_page/)
  page = {kind,items:[],next:null}
  await requestPage(kind,next)
  assert.equal(request.path,'/__speakly/content?kind='+kind+'&after='+encodeURIComponent(next))
  for (const invalid of [{kind:'wrong',items:[],next:null},{kind,items:Array(25).fill(1),next:null},
                         {kind,items:[]},{kind,items:[],next:'x'.repeat(161)}]) {
    page = invalid
    await assert.rejects(()=>requestPage(kind),/invalid_page/)
  }
}
const worker = load('worker/content.js')
assert.ok(worker.includes('const pageSize = 24') && worker.includes('const maxResponse = 384 * 1024'))
if (load('src/contentContract.js').includes('practiceKinds')) {
  assert.equal(digest(load('src/contentContract.js')),'b192f4511e5219905457ebaf6ce18ccea06aa7076693462dcdb897424f9582fb')
  assert.equal(digest(load('src/practiceCatalog.js')),'6ed74a942f2f32cd4945da3eacb3ad255b5f1ed9f62c2bacf22a1a15c40c63ef')
  const read = (path,key) => load(path).match(new RegExp('export const '+key+' = \\[([^\\]]+)\\]'))[1]
    .split(',').map(s=>s.trim().replaceAll("'","")).filter(v=>!v.startsWith('...'))
  assert.deepEqual([...read('src/contentContract.js','kinds'), ...read('src/practiceCatalog.js','practiceKinds')],kinds)
}
// Recipe for the native fixture: use only the same shipped public rows that
// feed the versioned seed, then the Worker's existing exercise adapter.
const { buildManifest } = await import('../../scripts/seed/manifest.js')
const { toExercise } = await import('../../src/contentAdapter.js')
const { validExercise } = await import('../../src/contentContract.js')
const manifest = buildManifest()
const fixture = {}
for (const [kind, expected] of Object.entries({film: 8, dialogue: 24, song: 6, watch: 24})) {
  const items = manifest.content_items.filter(item => item.kind === kind).map(item => {
    const id = item.id
    const segments = manifest.content_segments.filter(v => v.content_id === id)
    const exercises = manifest.content_exercises.filter(v => v.content_id === id)
    const media = manifest.content_media.filter(v => v.content_id === id).map(ref => ({
      ...manifest.media_assets.find(asset => asset.id === ref.asset_id), ...ref,
    }))
    assert.ok([segments, exercises].every(list => list.every((v, i) => v.position === i)))
    const exercise = toExercise({...item, segments, exercises, media})
    assert.ok(validExercise(kind, exercise))
    return {id, exercise}
  })
  assert.equal(items.length, expected)
  fixture[kind] = {kind, items, skipped: 0, next: null}
}
assert.equal(fixture.dialogue.items[0].exercise.filmId, fixture.film.items[0].id)
const output = fileURLToPath(new URL('../Generated/PublicCurriculum/', import.meta.url))
mkdirSync(output, {recursive:true})
assert.equal(realpathSync(output), resolve(output))
writeFileSync(resolve(output, 'worker-media.json'), JSON.stringify(fixture) + '\n')
console.log('Pinned public GET/cursor contract: 15 kind names, 10 native renderers; 62 media rows projected by the Worker adapter. No real requests.')
