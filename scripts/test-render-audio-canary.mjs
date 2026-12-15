import assert from 'node:assert/strict'
import worker from '../dist/server/index.js'
const origin='https://canary.example'
const path='/__speakly/diagnostics/render-audio'
const token='f'.repeat(64)
const headers={'origin':origin,'content-type':'audio/wav','x-speakly':'personal','oai-authenticated-user-id':'owner','oai-authenticated-user-email':'owner@example.test'}
const env={SPEAKLY_DIAGNOSTICS_OWNER_EMAIL:'owner@example.test',SPEAKLY_RENDER_CANARY_TOKEN:token}
const send=(h,body=new Uint8Array(4000),e=env)=>worker.fetch(new Request(origin+path,{method:'POST',headers:h,body}),e)
const original=globalThis.fetch, oldLog=console.log
let calls=0;const logs=[]
globalThis.fetch=async(url,init)=>{
 calls++
 assert.equal(url,'https://speakly-gemini-probe-sg.onrender.com/canary')
 assert.deepEqual(init.headers,{Authorization:'Bearer '+token,'Content-Type':'audio/wav'})
 assert.equal(init.body.byteLength,4000)
 assert.equal(init.redirect,'manual')
 return Response.json({status:200,reason:'ok',transcript:'PRIVATE_EXAMPLE',id:'d'.repeat(36),elapsedMs:400})
}
console.log=x=>logs.push(x)
try {
 assert.equal((await send({})).status,403)
 assert.equal((await send({...headers,origin:'https://other.example'})).status,403)
 assert.equal((await send(headers,undefined,{...env,SPEAKLY_RENDER_CANARY_TOKEN:''})).status,503)
 assert.equal((await send({...headers,'content-type':'text/plain'})).status,415)
 assert.equal((await send({...headers,'content-length':'900000'})).status,413)
 assert.equal(calls,0)
 const out=await send(headers)
 assert.equal(out.status,200)
 assert.equal(out.headers.get('cache-control'),'no-store')
 const data=await out.json()
 assert.equal(data.transcript,'PRIVATE_EXAMPLE')
 assert.equal(data.status,200)
 assert.equal(data.reason,'ok')
 assert.equal(data.requestId,out.headers.get('x-speakly-request-id'))
 assert.equal((await send(headers)).status,429)
 assert.equal(calls,1)
 assert.equal(logs.length,1)
 assert.doesNotMatch(logs.join(' '),/PRIVATE_EXAMPLE|fffffff/)
}finally{globalThis.fetch=original;console.log=oldLog}
console.log('Render canary: owner, origin, limits, secure forwarding, response and no transcript logs passed.')
