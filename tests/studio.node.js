import test from 'node:test'
import assert from 'node:assert/strict'
import {catalog,studioPrompt,studioLesson,studioRead,studioSave,studioGenerate,studioStorage,studioMemoryLesson} from '../src/studio.js'

const quiz={kind:'quiz',level:'A2',title:'At the store',titleVi:'Tại cửa hàng',payload:{questions:[
  {question:'Which sentence asks for a price?',choices:['How much is it?','What time is it?','Where is it?'],correct:0,explanation:'How much asks for a price.',explanationVi:'How much dùng để hỏi giá.'},
  {question:'Choose the currency.',choices:['Bread','Dollars','Apples'],correct:1,explanation:'Dollars are money.',explanationVi:'Đô la là tiền.'},
]}}
test('structured modes and privacy: example topics, level and original content',()=>{
  for (const kind of Object.keys(catalog)) assert.match(studioPrompt({kind,level:'B1',topic:'Xin đổi ca làm'}),/ORIGINAL.* CEFR B1/)
  assert.match(studioPrompt({kind:'grammar',level:'A2',topic:'Xin đổi ca làm\nThêm ví dụ'}),/Xin đổi ca làm Thêm ví dụ/)
  assert.throws(()=>studioPrompt({kind:'quiz',level:'B1',topic:'My email is example@example.net'}),SyntaxError)
  assert.throws(()=>studioPrompt({kind:'reading',level:'B9',topic:'Picnic'}),SyntaxError)
})
test('accepts correct quiz, rejects invalid indices, repeated choices and markup',()=>{
  assert.deepEqual(studioLesson(quiz),quiz)
  for (const change of [{correct:3},{correct:'0'},{choices:['Yes','yes','No']},{question:'<a>Fail</a>'}]) {
    const bad=structuredClone(quiz)
    Object.assign(bad.payload.questions[0],change)
    assert.throws(()=>studioLesson(bad),SyntaxError)
  }
})
test('saves only normalized lesson and isolates broken records',()=>{
 const storage={getItem(k){return this[k]},setItem(k,v){this[k]=v}}
 storage['speakly-studio-v1-invalid']='bogus'
 const saved=studioSave(storage,{...quiz,topic:'not persisted',rawKey:'not persisted'})
 assert.deepEqual(studioRead(storage),[saved])
 assert.doesNotMatch(storage[saved.id],/rawKey|not persisted/)
})
test('explicit compatible text request respects cancellation and validates output',async()=>{
 let calls=0
 const run=(settings,prompt,signal)=>{calls++;assert.match(prompt,/At a store/);assert.equal(signal.aborted,false);return {provider:'OpenAI-compatible',response:Response.json({choices:[{message:{content:JSON.stringify(quiz)}}]})}}
 const c=new AbortController()
 const input={kind:'quiz',level:'A2',topic:'At a store'}
 assert.deepEqual(await studioGenerate({provider:'compatible'},input,c.signal,{},run),quiz)
 c.abort()
 await assert.rejects(studioGenerate({provider:'compatible'},input,c.signal,{},run),{name:'AbortError'})
 assert.equal(calls,1)
})

const sampleTopicItems=(n,start=0)=>Array.from({length:n},(_,i)=>{
 const term='animal '+String.fromCharCode(97+((i+start)%26))+String.fromCharCode(97+Math.floor((i+start)/26))
 return {term,meaningVi:'một loài vật',sentence:'I saw the '+term+' near our house.',sentenceVi:'Tôi nhìn thấy con vật ở gần nhà.'}
})
const topicReply=items=>({provider:'OpenAI-compatible',response:Response.json({choices:[{message:{content:JSON.stringify({title:'Animals',titleVi:'Động vật',payload:{items}})}}]})})
test('all prompts include a parseable JSON example including a plugin',()=>{
 const modes={...catalog,dictation:{en:'Dictation',schema:'{"segments":["English sentence"],"translations":["Vietnamese sentence"]}'}}
 for (const kind of Object.keys(modes)) {
   const prompt=studioPrompt({kind,level:'B1',topic:'Animals'},modes)
   assert.equal(typeof JSON.parse(prompt.split('Example: ')[1].split('\n<topic>')[0]).payload,'object')
 }
})
test('50-topic exercise uses five sequential bounded groups, excludes prior terms, and reports counts',async()=>{
 const input={kind:'topic',level:'A2',topic:'Animals',count:50}
 const c=new AbortController(), prompts=[], counts=[]
 const run=async(_,prompt,signal)=>{
   assert.equal(signal,c.signal)
   const n=prompts.length
   prompts.push(prompt)
   return topicReply(sampleTopicItems(10,n*10))
 }
 const lesson=await studioGenerate({provider:'compatible'},input,c.signal,{},run,(done,total)=>{assert.equal(total,50);counts.push(done)})
 assert.equal(prompts.length,5)
 assert.match(prompts[4],/Return exactly 10/)
 assert.ok(prompts[4].includes(sampleTopicItems(1)[0].term))
 assert.deepEqual(counts,[10,20,30,40,50])
 assert.equal(new Set(lesson.payload.items.map(x=>x.term)).size,50)
})
test('single item accepts inflection; duplicates, incomplete, substring and multi-sentence items are rejected',async()=>{
 const input={kind:'topic',level:'A1',topic:'Animals',count:1},signal=new AbortController().signal
 const valid={term:'cat',meaningVi:'con mèo',sentence:'Two cats like our chair.',sentenceVi:'Hai con mèo thích ghế của chúng tôi.'}
 const get=(items,changes={})=>studioGenerate({provider:'compatible'},{...input,...changes},signal,{},()=>topicReply(items))
 assert.deepEqual((await get([valid])).payload.items,[valid])
 await assert.rejects(get([valid,valid]),SyntaxError)
 for(const sentence of ['They eat catfish here.','I have a cat! She sleeps.','My cat likes chairs']) await assert.rejects(get([{...valid,sentence}]),SyntaxError)
 await assert.rejects(get([valid],{count:0}),SyntaxError)
 await assert.rejects(get([valid],{count:51}),SyntaxError)
 let n=0
 await assert.rejects(studioGenerate({provider:'compatible'},{...input,count:11},signal,{},()=>topicReply(sampleTopicItems(n++===0?10:1))),SyntaxError)
})
test('cancellation after a topic batch never dispatches another',async()=>{
 const c=new AbortController();let calls=0
 await assert.rejects(studioGenerate({provider:'compatible'},{kind:'topic',level:'B1',topic:'Animals',count:30},c.signal,{},
   ()=>{calls++;return topicReply(sampleTopicItems(10))},()=>c.abort()),{name:'AbortError'})
 assert.equal(calls,1)
})

test('storage accessor tolerates denied getter and validates memory-only records',()=>{
 const host={get localStorage(){throw new DOMException('Access denied','SecurityError')}}
 assert.equal(studioStorage(host),null)
 assert.deepEqual(studioRead(studioStorage(host)),[])
 const {id,...record}=studioMemoryLesson(quiz)
 assert.match(id,/^speakly-studio-v1-/)
 assert.deepEqual(record,quiz)
 assert.throws(()=>studioMemoryLesson({...quiz,payload:{}}),SyntaxError)
})
