import { fixedAudio } from './diagnostics-fixture.js'
import { transcriptionReason } from '../src/transcription.js'

export const candidates = Object.freeze([
  ['gemini-transcribe-1', 'interaction'],
  ['gemini-3.5-transcribe', 'interaction'],
  ['gemini-3.5-flash-lite', 'recorded'],
  ['gemini-transcribe-live-1', 'live-stt'],
  ['gemini-3.5-transcribe-live', 'live-stt'],
  ['gemini-4-live', 'live-chat'],
  ['gemini-3.8-live', 'live-chat'],
  ['gemini-3.8-live-extended-thinking', 'live-chat'],
  ['gemini-3.1-flash-live-preview', 'live-chat'],
  ['gemini-2.5-flash-native-audio-preview-12-2025', 'live-chat'],
  ['gemini-4-live-translate', 'live-translate'],
  ['gemini-3.5-live-translate-preview', 'live-translate'],
  ['gemma-4-26b-a4b-it', 'unsupported'],
])
const base = 'https://generativelanguage.googleapis.com/'
const liveURL = base + 'ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent'
const attempts = new Map()
const waitMS = 20000

export async function authorised(request, env) {
  const email = request.headers.get('oai-authenticated-user-email') || ''
  if (env.SPEAKLY_DIAGNOSTICS_OWNER_EMAIL && request.headers.get('oai-authenticated-user-id') &&
      email.toLowerCase() === env.SPEAKLY_DIAGNOSTICS_OWNER_EMAIL.trim().toLowerCase()) return true
  const token = request.headers.get('x-speakly-diagnostic-token') || ''
  const expected = env.SPEAKLY_DIAGNOSTICS_TOKEN_SHA256 || ''
  const until = Date.parse(env.SPEAKLY_DIAGNOSTICS_TOKEN_EXPIRES || '')
  if (!/^[a-f0-9]{64}$/.test(token) || !/^[a-f0-9]{64}$/.test(expected) || !(Date.now() < until)) return false
  const bytes = new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(token)))
  const actual = Array.from(bytes, b => b.toString(16).padStart(2,'0')).join('')
  let diff = 0
  for (let i=0;i<64;i++) diff |= actual.charCodeAt(i) ^ expected.charCodeAt(i)
  return diff === 0
}
function b64(bytes) {
  let s = ''
  for (let i=0;i<bytes.length;i+=8192) s += String.fromCharCode(...bytes.subarray(i,i+8192))
  return btoa(s)
}
function wavBytes(pcm) {
  const result = new Uint8Array(44 + pcm.length)
  const view = new DataView(result.buffer)
  for (const [at, text] of [[0,'RIFF'],[8,'WAVEfmt '],[36,'data']])
    result.set(new TextEncoder().encode(text),at)
  for (const [at,n] of [[4,36 + pcm.length],[16,16],[24,16000],[28,32000],[40,pcm.length]]) view.setUint32(at,n,true)
  for (const [at,n] of [[20,1],[22,1],[32,2],[34,16]]) view.setUint16(at,n,true)
  result.set(pcm,44)
  return result
}
function safeReason(info, status) {
  return transcriptionReason(info) || ({400:'invalid_request',401:'key',403:'permission',404:'model',429:'quota',503:'unavailable'})[status] ||
    (status>=500 ? 'upstream' : 'http')
}
function parseJSON(response) {
  return response.json().catch(() => null)
}
function output(info) {
  return Boolean(info?.output_text?.trim?.() ||
    info?.steps?.some?.(s=>s?.content?.some?.(c=>c?.text?.trim?.())) ||
    info?.outputs?.some?.(c=>c?.text?.trim?.()) ||
    info?.candidates?.some?.(c=>c?.content?.parts?.some?.(p=>!p?.thought && p?.text?.trim?.())))
}
async function timedFetch(url, init, controller) {
  return fetch(url, { ...init, redirect: 'manual', signal: controller.signal })
}
async function recorded(model, mode, key, pcm, controller) {
  const bytes = b64(wavBytes(pcm))
  const typed = mode === 'interaction'
  const payload = typed ? {
    model, store:false, input:[{type:'audio',mime_type:'audio/wav',data:bytes}],
    generation_config:{transcription_config:{language_codes:['en-US'],mode:{type:'verbatim',timestamp_granularities:['word']}}},
  } : {
    contents:[{role:'user',parts:[{inlineData:{mimeType:'audio/wav',data:bytes}},{text:'Transcribe the words actually spoken. Return only the transcript.'}]}],
    generationConfig:{maxOutputTokens:128,thinkingConfig:{thinkingLevel:'minimal'}},
  }
  const r = await timedFetch(base + (typed?'v1beta/interactions':'v1beta/models/'+model+':generateContent'), {
    method:'POST', headers:{'x-goog-api-key':key,'content-type':'application/json'}, body:JSON.stringify(payload),
  },controller)
  const data = await parseJSON(r)
  if (!r.ok) return {status:r.status,reason:safeReason(data,r.status),stage:'upstream'}
  return {status:r.status,reason: output(data) ? 'ok' : 'no_output',stage:'completed',output:output(data)}
}
async function realtime(model, mode, key, pcm, controller) {
  const r = await timedFetch(liveURL,{headers:{Upgrade:'websocket','x-goog-api-key':key}},controller)
  const ws = r.webSocket
  if (!ws) return {status:r.status,reason:safeReason(await parseJSON(r),r.status),stage:'handshake'}
  const config = {responseModalities:[mode==='live-stt'?'TEXT':'AUDIO']}
  if (mode==='live-translate') config.translationConfig = {targetLanguageCode:'vi'}
  const setup = {model:'models/'+model,generationConfig:config,inputAudioTranscription:mode==='live-stt'?{languageCodes:['en-US']}:{}}
  if (mode!=='live-stt') setup.outputAudioTranscription = {}
  let stage = 'setup'
  let hadTranscript = false
  let hadOutputAudio = false
  return await new Promise(resolve=>{
    let done = false
    const timer = setTimeout(()=>finish({status:101,reason:'timeout',stage}),waitMS)
    function finish(result) {
      if (done) return
      done = true
      clearTimeout(timer)
      try { ws.close(1000,'Diagnostic finished') } catch {}
      resolve({...result,inputTranscript:hadTranscript,outputAudio:hadOutputAudio})
    }
    function success() { finish({status:101,reason:'ok',stage:'completed',output:true}) }
    ws.addEventListener('message',e=>{
      if(done) return
      let m
      try {
        m = JSON.parse(typeof e.data==='string'?e.data:new TextDecoder().decode(e.data))
      } catch { return finish({status:101,reason:'decode',stage}) }
      if (m.error) {
        const code = Number(m.error.code)
        const status = code>=400 && code<=599?code:101
        return finish({status,reason:safeReason(m,status),stage})
      }
      if (m.setupComplete && stage==='setup') {
        stage = 'audio'
        try {
          for (let i=0;i<pcm.length;i+=6400)
            ws.send(JSON.stringify({realtimeInput:{audio:{mimeType:'audio/pcm;rate=16000',data:b64(pcm.subarray(i,i+6400))}}}))
          ws.send(JSON.stringify({realtimeInput:{audioStreamEnd:true}}))
        } catch { finish({status:101,reason:'websocket',stage}) }
      }
      const sc = m.serverContent
      if (!sc || stage!=='audio') return
      hadTranscript ||= Boolean(sc.inputTranscription?.text?.trim?.())
      hadOutputAudio ||= Boolean(sc.modelTurn?.parts?.some?.(p=>p?.inlineData?.mimeType?.startsWith?.('audio/')))
      if ((mode==='live-stt' && hadTranscript) || (mode!=='live-stt' && hadOutputAudio)) success()
      else if (sc.turnComplete) finish({status:101,reason:'no_output',stage})
    })
    ws.addEventListener('close',e=>{
      const reason = transcriptionReason({error:{message:typeof e.reason==='string'?e.reason:''}}) || (e.code===1013?'unavailable':'websocket_closed')
      finish({status:101,closeCode:e.code,reason,stage})
    })
    ws.addEventListener('error',()=>finish({status:101,reason:'websocket',stage}))
    try { ws.binaryType='arraybuffer'; ws.accept(); ws.send(JSON.stringify({setup})) }
    catch { finish({status:101,reason:'websocket',stage}) }
  })
}

function response(data,status=200) {
  const headers = {'Cache-Control':'no-store','X-Content-Type-Options':'nosniff'}
  if(data.requestId) headers['X-Speakly-Request-Id'] = data.requestId
  return Response.json(data,{status,headers})
}

export async function diagnostic(request,env,keys) {
  const url = new URL(request.url)
  if (!await authorised(request,env)) return response({error:'owner_required'},403)
  if (request.method==='GET') return response({models:candidates,slots:keys.gemini.length})
  if (request.method!=='POST' || request.headers.get('origin')!==url.origin ||
    request.headers.get('x-speakly')!=='personal' ||
    (request.headers.has('sec-fetch-site') && request.headers.get('sec-fetch-site')!=='same-origin')) return response({error:'request_not_allowed'},403)
  if (!/^application\/json\b/i.test(request.headers.get('content-type')||'')) return response({error:'json_required'},415)
  const reader=request.body?.getReader()
  let size=0, chunks=[]
  if (!reader) return response({error:'invalid_selection'},400)
  while(true) {
    const {value,done}=await reader.read()
    if(done) break
    size+=value.byteLength
    if(size>512) { await reader.cancel().catch(()=>{}); return response({error:'invalid_selection'},400) }
    chunks.push(new TextDecoder().decode(value))
  }
  let data
  try { data=JSON.parse(chunks.join('')) } catch {}
  const selected=candidates.find(([model])=>model===data?.model)
  const slot=data?.slot
  if (!selected || !Number.isInteger(slot) || slot<1 || slot>keys.gemini.length ||
      Object.keys(data).some(k=>k!=='slot'&&k!=='model'))
    return response({error:'invalid_selection'},400)
  const [model,mode]=selected
  if (mode==='unsupported') return response({model,mode,slot,status:null,reason:'no_audio_support'})
  const now=Date.now()
  for (const [id,until] of attempts) if (until<=now) attempts.delete(id)
  const id=model+':'+slot
  if (attempts.has(id)) return response({model,mode,slot,status:null,reason:'diagnostic_cooldown'},429)
  attempts.set(id,now+120000)
  const requestId=crypto.randomUUID()
  let result
  let phase='fixture'
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), waitMS)
  try {
    const pcm=Uint8Array.from(atob(fixedAudio), c=>c.charCodeAt(0))
    phase=mode.startsWith('live-')?'handshake':'upstream'
    result=mode.startsWith('live-') ? await realtime(model,mode,keys.gemini[slot-1],pcm,controller) :
      await recorded(model,mode,keys.gemini[slot-1],pcm,controller)
  } catch(e) {
    const faultType=['TypeError','RangeError','InvalidCharacterError','ReferenceError','NotSupportedError'].includes(e?.name)?e.name:undefined
    result={status:null,reason:controller.signal.aborted?'timeout':phase==='fixture'?'fixture_invalid':'network',stage:phase,faultType}
  } finally {
    clearTimeout(timer)
  }
  const ingress=typeof request.cf?.colo==='string' && /^[A-Z]{3}$/.test(request.cf.colo)?request.cf.colo:undefined
  const safe={event:'speakly.diagnostic',requestId,time:new Date().toISOString(),model,mode,slot,ingress,durationMs:Date.now()-now,...result}
  console[safe.reason==='ok'?'log':'error'](JSON.stringify(safe))
  return response(safe)
}


// A diagnostic destination can see a different egress from the Google request.
let lastProbe=0
const geoProvider='AWS CheckIP + GeoJS'
async function sampleIP(controller) {
  let stage='aws_checkip'
  try {
    const r=await timedFetch('https://checkip.amazonaws.com/',{headers:{Accept:'text/plain'},cache:'no-store'},controller)
    if (!r.ok) return {provider:geoProvider,stage,status:r.status,reason:r.status===429?'rate_limited':'provider_error'}
    const raw=(await r.text()).trim()
    let id
    if (/^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$/.test(raw)&&raw.split('.').every(x=>Number(x)<=255)) id=raw
    if (!id && raw.includes(':') && /^[a-f:0-9.]{2,45}$/i.test(raw)) {
      try { id=new URL('http://['+raw+']/').hostname.slice(1,-1) } catch {}
    }
    if (!id)
      return {provider:geoProvider,stage,status:r.status,reason:'invalid_location_response',replyLength:Math.min(raw.length,4096)}
    if (id==='2a06:98c0:3600::103')
      return {provider:geoProvider,stage,status:r.status,reason:'cloudflare_placeholder'}
    stage='geojs'
    const g=await timedFetch('https://get.geojs.io/v1/ip/geo/'+id+'.json',{headers:{Accept:'application/json'},cache:'no-store'},controller)
    if (!g.ok) return {provider:geoProvider,stage,status:g.status,reason:g.status===429?'rate_limited':'provider_error'}
    const p=await parseJSON(g)
    const loc=value=>typeof value==='string'&&value.length<=75&&/^[\p{L}\p{N} ,.'’()-]+$/u.test(value)?value:undefined
    let identified=p?.ip
    if (typeof identified==='string'&&identified.includes(':')&&/^[a-f:0-9.]{2,45}$/i.test(identified)) {
      try { identified=new URL('http://['+identified+']/').hostname.slice(1,-1) } catch {}
    }
    if (identified!==id) return {provider:geoProvider,stage,status:g.status,reason:'invalid_location_response'}
    const country=typeof p.country_code==='string'&&/^[A-Z]{2}$/.test(p.country_code)&&!['XX','ZZ'].includes(p.country_code)?p.country_code:undefined
    if (!country) return {provider:geoProvider,stage,status:g.status,reason:'unknown_location'}
    return {provider:geoProvider,stage,status:g.status,reason:'ok',country,
      city:loc(p.city),region:loc(p.region),org:loc(p.organization_name || p.organization),
      asn:Number.isSafeInteger(p.asn)&&p.asn>0?p.asn:undefined,addressFamily:id.includes(':')?6:4,
    }
  } catch { return {provider:geoProvider,stage,status:null,reason:controller.signal.aborted?'timeout':'network'} }
}
export async function egressDiagnostic(request,env,keys) {
  const url=new URL(request.url)
  if (!await authorised(request,env)) return response({error:'owner_required'},403)
  if (url.search || request.method!=='POST' || request.headers.get('origin')!==url.origin ||
      request.headers.get('x-speakly')!=='personal' ||
      (request.headers.has('sec-fetch-site')&&request.headers.get('sec-fetch-site')!=='same-origin') ||
      Number(request.headers.get('content-length')||0)>0) return response({error:'request_not_allowed'},403)
  const now=Date.now()
  if (now-lastProbe<6000) return response({error:'diagnostic_cooldown'},429)
  lastProbe=now
  const requestId=crypto.randomUUID()
  const controller=new AbortController()
  const timer=setTimeout(()=>controller.abort(),10000)
  const model='gemini-transcribe-1'
  const pcm=Uint8Array.from(atob(fixedAudio),c=>c.charCodeAt(0))
  try {
    const [location,google]=await Promise.all([
      sampleIP(controller),
      keys.gemini[0]?recorded(model,'interaction',keys.gemini[0],pcm,controller)
        .catch(()=>({status:null,reason:controller.signal.aborted?'timeout':'network'})):
        Promise.resolve({status:null,reason:'no_key'}),
    ])
    const ingress=typeof request.cf?.colo==='string'&&/^[A-Z]{3}$/.test(request.cf.colo)?request.cf.colo:undefined
    const result={event:'speakly.egress_probe',time:new Date().toISOString(),requestId,model,slot:1,ingress,location,google,durationMs:Date.now()-now}
    console[google.reason==='ok'&&location.reason==='ok'?'log':'error'](JSON.stringify(result))
    return response(result)
  } finally {clearTimeout(timer)}
}

const CANARY_MAX = 800044 // WAV PCM mono at 16 kHz, up to 25 seconds.
const CANARY_URL = 'https://speakly-gemini-probe-sg.onrender.com/canary'
const canaryReasons = new Set(['ok','region','quota','permission','key','model','empty','timeout','network','unavailable','invalid_request','upstream','http','gemini_key_not_configured','cooldown','invalid_audio','audio_too_large'])
let lastRenderCanary=0
export async function renderAudioCanary(request,env) {
  const url=new URL(request.url)
  if (!await authorised(request,env)) return response({error:'owner_required'},403)
  if (url.search || request.method!=='POST' || request.headers.get('origin')!==url.origin ||
      request.headers.get('x-speakly')!=='personal' ||
      (request.headers.has('sec-fetch-site') && request.headers.get('sec-fetch-site')!=='same-origin'))
    return response({error:'request_not_allowed'},403)
  const key=env.SPEAKLY_RENDER_CANARY_TOKEN
  if (!/^[a-f0-9]{64}$/.test(key||'')) return response({error:'canary_not_configured'},503)
  if ((request.headers.get('content-type')||'').toLowerCase()!=='audio/wav') return response({error:'invalid_audio'},415)
  if (Number(request.headers.get('content-length')||0)>CANARY_MAX) return response({error:'audio_too_large'},413)
  if (Date.now()-lastRenderCanary<10000) return response({error:'cooldown'},429)
  lastRenderCanary=Date.now()
  const stream=request.body?.getReader()
  if (!stream) return response({error:'invalid_audio'},400)
  const pieces=[]
  let size=0
  while(true) {
    const {value,done}=await stream.read()
    if (done) break
    size+=value.byteLength
    if (size>CANARY_MAX) {await stream.cancel().catch(()=>{});return response({error:'audio_too_large'},413)}
    pieces.push(value)
  }
  if(size<3244) return response({error:'invalid_audio'},400)
  const data=new Uint8Array(size)
  let offset=0
  for(const piece of pieces){data.set(piece,offset);offset+=piece.byteLength}
  const id=crypto.randomUUID(), controller=new AbortController()
  const stop=()=>controller.abort()
  if(request.signal?.aborted) stop()
  request.signal?.addEventListener('abort',stop,{once:true})
  const timer=setTimeout(stop,78000)
  let safe
  try {
    const r=await timedFetch(CANARY_URL,{method:'POST',headers:{Authorization:'Bearer '+key,'Content-Type':'audio/wav'},body:data},controller)
    const v=await parseJSON(r)
    const status=Number.isInteger(v?.status)&&v.status>=100&&v.status<=599?v.status:null
    const reason=canaryReasons.has(v?.reason)?v.reason:canaryReasons.has(v?.error)?v.error:r.status===503?'unavailable':'http'
    const transcript=reason==='ok'&&typeof v?.transcript==='string'?v.transcript.slice(0,6000):undefined
    safe={requestId:id,model:'gemini-transcribe-1',status,reason,renderHttp:r.status,
      elapsedMs:Number.isSafeInteger(v?.elapsedMs)&&v.elapsedMs>=0&&v.elapsedMs<=78000?v.elapsedMs:undefined,
      renderId:typeof v?.id==='string'&&/^[a-f0-9-]{36}$/.test(v.id)?v.id:undefined}
    console[reason==='ok'?'log':'error'](JSON.stringify({event:'speakly.render_canary',...safe}))
    return response({...safe,transcript},r.ok?200:r.status>=400&&r.status<=599?r.status:502)
  } catch {
    safe={event:'speakly.render_canary',requestId:id,reason:controller.signal.aborted?'timeout':'network'}
    console.error(JSON.stringify(safe))
    return response(safe,controller.signal.aborted?504:502)
  } finally {
    clearTimeout(timer)
    request.signal?.removeEventListener('abort',stop)
  }
}
