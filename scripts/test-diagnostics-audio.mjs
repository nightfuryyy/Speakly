import assert from 'node:assert/strict'
import { fixedAudio } from '../worker/diagnostics-fixture.js'
import worker from '../dist/server/index.js'
const url='https://speakly-test.chatgpt.site'
const path='/__speakly/diagnostics/audio'
const owner={'oai-authenticated-user-email':'owner@example.test','oai-authenticated-user-id':'fixture-subject'}
const headers={'x-speakly':'personal','content-type':'application/json',origin:url}
const fixture=Buffer.from(fixedAudio,'base64')
const env={
 SPEAKLY_DIAGNOSTICS_OWNER_EMAIL:'owner@example.test',
 GEMINI_API_KEY_1:'AQ.syntheticONE',GEMINI_API_KEY_2:'AQ.syntheticTWO',

}
const post=(mode,slot=1,extra={},who=owner)=>worker.fetch(new Request(url+path,{method:'POST',headers:{...headers,...who,...extra},body:JSON.stringify({model:mode,slot})}),env)
const get=(who=owner)=>worker.fetch(new Request(url+path,{headers:who}),env)
const originalFetch=globalThis.fetch
const originalError=console.error, originalLog=console.log
const logs=[], calls=[]
console.error=console.log=(s)=>logs.push(s)
class StubSocket extends EventTarget {
 accept() {}
 close() {}
 send(raw) {
  const m=JSON.parse(raw)
  if(m.setup) queueMicrotask(()=>this.dispatchEvent(new MessageEvent('message',{data:JSON.stringify({setupComplete:{}})})))
  if(m.realtimeInput?.audioStreamEnd) queueMicrotask(()=>this.dispatchEvent(new MessageEvent('message',{data:JSON.stringify({serverContent:{inputTranscription:{text:'DO_NOT_LOG_TRANSCRIPT'},turnComplete:true}})})))
 }
}
globalThis.fetch=async (url,opts)=>{
 calls.push({url,opts})
 if(opts.headers.Upgrade) return {status:101,webSocket:new StubSocket()}
 if(url.endsWith(':generateContent')) {
  assert.equal(opts.headers['x-goog-api-key'],env.GEMINI_API_KEY_2)
  const data=JSON.parse(opts.body)
  const bytes=Buffer.from(data.contents[0].parts[0].inlineData.data,'base64')
  assert.equal(bytes.toString('ascii',0,4),'RIFF')
  assert.deepEqual(bytes.subarray(44),fixture)
  return Response.json({candidates:[{content:{parts:[{text:'DO_NOT_LOG_TRANSCRIPT'}]}}]})
 }
 assert.equal(JSON.parse(opts.body).store,false)
 return Response.json({error:{status:'FAILED_PRECONDITION',message:'User location is not supported for the API use. DO_NOT_LOG_TRANSCRIPT.'}},{status:400})
}
try {
 assert.equal((await get({})).status,403)
 assert.equal((await get({'oai-authenticated-user-email':'owner@example.test'})).status,403)
 assert.equal((await get({'oai-authenticated-user-id':'other','oai-authenticated-user-email':'other@example.test'})).status,403)
 const catalog=await (await get()).json()
 assert.equal(catalog.models.length,13);assert.equal(catalog.slots,2)
 assert.equal((await post('gemini-transcribe-1',1,{origin:'https://another.example'})).status,403)
 assert.equal((await post('gemini-transcribe-1',1,{'sec-fetch-site':'cross-site'})).status,403)
 assert.equal((await post('unknown')).status,400)
 assert.equal((await post('gemini-transcribe-1',3)).status,400)
 assert.equal((await (await post('gemma-4-26b-a4b-it')).json()).reason,'no_audio_support')
 assert.equal(calls.length,0)
 const rr=await post('gemini-transcribe-1')
 const failed=await rr.json();assert.equal(failed.status,400);assert.equal(failed.reason,'region')
 assert.equal(rr.headers.get('x-speakly-request-id'),failed.requestId)
 assert.equal((await post('gemini-transcribe-1')).status,429)
 const ready=await (await post('gemini-3.5-flash-lite',2)).json()
 assert.equal(ready.reason,'ok');assert.equal(ready.output,true)
 const live=await (await post('gemini-transcribe-live-1')).json()
 assert.equal(live.reason,'ok');assert.equal(live.status,101);assert.equal(live.inputTranscript,true)
 assert.equal(calls.length,3)
 assert.equal(logs.length,3);assert(!JSON.stringify([failed,ready,live,logs]).includes('DO_NOT_LOG_TRANSCRIPT'))
 assert(!JSON.stringify([failed,ready,live,logs]).includes('AQ.synthetic'))
} finally {
 globalThis.fetch=originalFetch; console.error=originalError;console.log=originalLog
}
console.log('Diagnostic: owner auth, fixed audio, key slots, cross-origin, cooldown, 400 region, REST, Live and redacted logs passed.')
