import assert from 'node:assert/strict'
import worker from '../dist/server/index.js'
const origin='https://speakly-gateway.example'
const localKey='AQ.localTestNeverToRender'
const groqKey='gsk_mockKeptOnSites'
const token='b'.repeat(64)
const base='https://generativelanguage.googleapis.com/v1beta/'
const env={GEMINI_API_KEY_1:localKey,GROQ_API_KEY_1:groqKey,SPEAKLY_RENDER_GEMINI_SLOTS:'8',
  SPEAKLY_RENDER_CANARY_TOKEN:token,SPEAKLY_GEMINI_RENDER_MODE:'all',SPEAKLY_DIAGNOSTICS_OWNER_EMAIL:'owner@example.test'}
const headers={Origin:origin,'x-speakly':'personal','Content-Type':'application/json'}
const req=(path,body,h=headers,e=env)=>worker.fetch(new Request(origin+path,{method:'POST',headers:h,
  ...(body===undefined?{}:{body:JSON.stringify(body)})}),e)
const original=globalThis.fetch,log=console.error
const seen=[],logs=[]
let answer='ok'
console.error=x=>logs.push(x)
globalThis.fetch=async (url,opts)=>{
  seen.push({url,opts})
  if(url.startsWith('https://api.groq.com/')){
    assert.equal(opts.headers.Authorization,'Bearer '+groqKey)
    assert.deepEqual(JSON.parse(opts.body).messages,[{role:'user',content:'Text only'}])
    return Response.json({choices:[]})
  }
  if(url.startsWith(base)){
    assert.equal(opts.headers['x-goog-api-key'],localKey)
    return Response.json({models:[]})
  }
  assert.match(url,/^https:\/\/speakly-gemini-probe-sg\.onrender\.com\/gateway(?:\/live-ticket)?$/)
  assert.equal(opts.headers.Authorization,'Bearer '+token)
  assert.equal(opts.headers['x-goog-api-key'],undefined)
  assert.doesNotMatch(opts.body,/localTestNeverToRender|gsk_mock|bbbbbbbb/)
  if(url.endsWith('live-ticket'))return Response.json({liveTicket:'4'.repeat(48)})
  if(answer==='rate')return Response.json({error:{reason:'quota',quotaScope:'model',details:[{retryDelay:'12s'}]}},
    {status:429,headers:{'Retry-After':'12','X-Speakly-Gateway-Id':'1'.repeat(36)}})
  if(answer==='region')return Response.json({error:{reason:'region'}},{status:400})
  return Response.json({outputs:[{text:'synthetic'}]})
}
try{
  const endpoint='/__speakly/provider'
  const config='/__speakly/config'
  const list={url:base+'models?pageSize=1000',slot:'server-gemini-8',data:null}
  assert.equal((await (await req(config)).json()).gemini,8)
  assert.equal((await (await req(config)).json()).geminiRender,true)
  assert.equal((await req(endpoint,list,{...headers,Origin:'https://other.example'})).status,403)
  assert.equal((await req(endpoint,{...list,url:'https://other.example/'})).status,403)
  assert.equal((await req(endpoint,{...list,slot:'server-gemini-9'})).status,403)
  assert.equal(seen.length,0)
  assert.equal((await req(endpoint,list)).status,200)
  assert.equal(JSON.parse(seen.at(-1).opts.body).slot,8)
  const settings={...env,SPEAKLY_GEMINI_RENDER_MODE:'owner'}
  assert.equal((await (await req(config,undefined,headers,settings)).json()).gemini,1)
  assert.equal((await req(endpoint,{...list,slot:'server-gemini-1'},headers,settings)).status,200)
  assert.equal(seen.at(-1).url,list.url)
  const owner={...headers,'oai-authenticated-user-id':'x','oai-authenticated-user-email':'owner@example.test'}
  assert.equal((await req(endpoint,list,owner,settings)).status,200)
  const preview={...settings,SPEAKLY_AI_OWNER_ONLY:'1'}
  const before=seen.length
  const guestConfig=await (await req(config,undefined,headers,preview)).json()
  assert.deepEqual(guestConfig,{gemini:0,groq:0,orpheus:0,geminiRender:false,managedSignIn:true})
  const other={...owner,'oai-authenticated-user-email':'visitor@example.test'}
  assert.equal((await (await req(config,undefined,other,preview)).json()).groq,0)
  assert.equal((await req(endpoint,list,headers,preview)).status,403)
  assert.equal((await req(endpoint,list,other,preview)).status,403)
  assert.equal((await req('/__speakly/captions',{},headers,preview)).status,403)
  assert.equal(seen.length,before)
  const ownerConfig=await (await req(config,undefined,owner,preview)).json()
  assert.equal(ownerConfig.gemini,8)
  assert.equal(ownerConfig.groq,1)
  assert.equal((await req(endpoint,list,owner,preview)).status,200)
  const real={url:base+'interactions',slot:'server-gemini-3',data:{model:'gemini-transcribe-1',store:false,input:[]}}
  assert.equal((await req(endpoint,real)).status,200)
  assert.equal(JSON.parse(seen.at(-1).opts.body).data.store,false)
  for(const model of ['gemini-3.8-flash-lite-tts','gemini-transcribe-1']){
    const r=await req(endpoint,{...real,data:{...real.data,model}})
    assert.equal(r.status,200)
  }
  const getLive={...real,url:base+'auth_tokens',data:{uses:1,bidiGenerateContentSetup:{model:'models/gemini-transcribe-live-1'}}}
  const live=await req(endpoint,getLive)
  assert.equal((await live.json()).liveTicket,'4'.repeat(48))
  assert.deepEqual(JSON.parse(seen.at(-1).opts.body),{slot:3})
  const generate={...real,url:base+'models/gemini-3.5-flash-lite:generateContent',data:{contents:[]}}
  answer='rate'
  const rate=await req(endpoint,generate)
  assert.equal(rate.status,429);assert.equal(rate.headers.get('retry-after'),'12')
  assert.deepEqual((await rate.json()).error.details,[{retryDelay:'12s'}])
  const logged=JSON.parse(logs.at(-1));assert.equal(logged.gateway,'render');assert.equal(logged.quotaScope,'model')
  answer='region'
  const failure=await req(endpoint,generate)
  assert.equal(failure.status,400);assert.equal((await failure.json()).error.reason,'region')
  assert.equal((await req(endpoint,{url:'https://api.groq.com/openai/v1/chat/completions',slot:'server-groq-1',data:{model:'qwen/qwen3.8-27b',messages:[{role:'user',content:'Text only'}]}})).status,200)
}finally{globalThis.fetch=original;console.error=log}
console.log('Gateway: managed eight slots, owner rollout, allowlist, model / ASR / TTS / Live routes, quota, region, unchanged Groq passed.')
