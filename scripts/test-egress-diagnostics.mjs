import assert from 'node:assert/strict'
import worker from '../dist/server/index.js'
const here='https://egress-test.chatgpt.site'
const path='/__speakly/diagnostics/egress'
const secret='AQ.fakePrivateKey'
const headers={'oai-authenticated-user-id':'owner','oai-authenticated-user-email':'owner@example.test',origin:here,'x-speakly':'personal'}
const env={SPEAKLY_DIAGNOSTICS_OWNER_EMAIL:'owner@example.test',GEMINI_API_KEY_1:secret}
const send=(h={},method='POST')=>worker.fetch(new Request(here+path,{method,headers:h,...(method==='POST'?{body:''}:{})}),env)
const f=globalThis.fetch, c=console.error
const logs=[],calls=[]
let scenario="ok"
const realNow=Date.now
let tick=realNow()
Date.now=()=>tick
console.error=(x)=>logs.push(x)
globalThis.fetch=async(url,init)=>{
 calls.push(url)
 if(url==='https://checkip.amazonaws.com/'){
   assert.deepEqual(init.headers,{Accept:'text/plain'})
   assert.equal(init.redirect,'manual')
   if(scenario==='invalid') return new Response('unexpected')
   if(scenario==='ipv6') return new Response('2001:db8::1')
   return new Response('192.0.2.8\n')
 }
 if(new URL(url).origin==='https://get.geojs.io'){
   if(scenario==='ipv6') {
     assert.equal(url,'https://get.geojs.io/v1/ip/geo/2001:db8::1.json')
     return Response.json({ip:'2001:0db8:0:0::1',country_code:'VN'})
   }
   assert.equal(url,'https://get.geojs.io/v1/ip/geo/192.0.2.8.json')
   assert.deepEqual(init.headers,{Accept:'application/json'})
   if(scenario==='quota') return new Response(null,{status:429})
   return Response.json({ip:'192.0.2.8',country_code:'VN',city:'Hanoi',organization_name:'Example Network',asn:123,hostname:'private.invalid',loc:'redact-me'})
 }
 assert.equal(init.headers['x-goog-api-key'],secret)
 const sent=JSON.parse(init.body);assert.equal(sent.store,false)
 return Response.json({error:{status:'FAILED_PRECONDITION',message:'User location is not supported for the API use.'}},{status:400})
}
try {
 assert.equal((await send()).status,403)
 assert.equal((await send(headers,'GET')).status,403)
 assert.equal((await send({...headers,origin:'https://other.example'})).status,403)
 assert.equal((await send({...headers,'content-length':'10'})).status,403)
 assert.equal(calls.length,0)
 const r=await send(headers)
 assert.equal(r.status,200)
 const x=await r.json()
 assert.equal(x.requestId,r.headers.get('x-speakly-request-id'))
 assert.equal(x.location.country,'VN')
 assert.equal(x.location.addressFamily,4)
 assert.equal(x.location.asn,123)
 assert.equal(x.location.reason,'ok')
 assert.equal(x.google.status,400);assert.equal(x.google.reason,'region')
 assert.equal((await send(headers)).status,429)
 assert.equal(calls.length,3)
 assert.equal(logs.length,1)
 assert.doesNotMatch(JSON.stringify([logs,x]),/192\.0\.2\.8|private\.invalid|redact-me|fakePrivateKey/)
 for (const [mode,reason,status] of [['quota','rate_limited',429],['invalid','invalid_location_response',200]]) {
   scenario=mode; tick+=7000
   const {location,google}=await (await send(headers)).json()
   assert.equal(location.status,status);assert.equal(location.reason,reason);assert.equal(location.country,undefined)
   assert.equal(google.reason,'region')
 }
 scenario='ipv6';tick+=7000
 const ipv6=(await (await send(headers)).json()).location
 assert.equal(ipv6.addressFamily,6);assert.equal(ipv6.country,'VN')
 assert.doesNotMatch(JSON.stringify([ipv6,logs]),/2001:(0?db8)/)
 assert.doesNotMatch(JSON.stringify(logs),/192\.0\.2\.8/)
}finally{globalThis.fetch=f;console.error=c;Date.now=realNow}
console.log('Owner-only paired AWS/GeoJS/Gemini probe: allowlist, regional error, redaction and cooldown passed.')
