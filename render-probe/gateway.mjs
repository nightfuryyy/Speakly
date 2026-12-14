import { randomUUID } from 'node:crypto'

const GOOGLE = 'https://generativelanguage.googleapis.com/v1beta/'
const models = new Set(['gemini-3.5-flash-lite','gemini-3.6-flash','gemini-3.8-flash','gemini-3.1-flash-lite','gemini-4-hydrogen'])
const interactions = new Set(['gemini-transcribe-1','gemini-3.8-flash-lite-tts'])
const max = 20*1024*1024
const cooldowns=new Map()
let minute=0, requests=0, pending=0

export function loadKeys(){
  const result=[],seen=new Set()
  for(let n=1;n<=8;n++){
    const key=process.env['GEMINI_API_KEY_'+n]?.trim()
    if(!key||! /^(?:AQ\.|AIza)[A-Za-z0-9_.-]+$/.test(key)||seen.has(key))continue
    seen.add(key)
    const g=process.env['GEMINI_PROJECT_GROUP_'+n]?.trim()
    result.push({key,group:g&&/^[\w-]{1,40}$/.test(g)?g:'shared'})
  }
  const key=process.env.GEMINI_API_KEY?.trim()
  return result.length?result:key&&/^(?:AQ\.|AIza)[A-Za-z0-9_.-]+$/.test(key)?[{key,group:'shared'}]:[]
}
export function validate(input) {
  if(!input||typeof input!=='object'||Array.isArray(input)||Object.keys(input).some(k=>!['slot','route','data'].includes(k))||
      !Number.isInteger(input.slot)||input.slot<1||input.slot>8||typeof input.route!=='string'||input.route.length>1800)return
  const {route,data}=input
  if(data===null && /^models\?pageSize=1000(?:&pageToken=[a-zA-Z0-9.%_~+-]+)?$/.test(route))return {route,op:'models',method:'GET'}
  if(!data||typeof data!=='object'||Array.isArray(data))return
  if(route==='interactions'&&data.store===false&&interactions.has(data.model)&&Array.isArray(data.input)&&data.input.length<=6){
    const {model,input,response_format,generation_config}=data
    return {route,op:model==='gemini-transcribe-1'?'transcribe':'tts',model,method:'POST',
      data:{model,input,store:false,response_format,generation_config}}
  }
  const m=/^models\/([a-z0-9.-]+):generateContent$/.exec(route)?.[1]
  if(m&&models.has(m)&&Array.isArray(data.contents)&&data.contents.length>0&&data.contents.length<=20){
    const {responseMimeType,temperature,maxOutputTokens,thinkingConfig}=data.generationConfig||{}
    return {route,op:'generate',model:m,method:'POST',data:{contents:data.contents,
      generationConfig:{responseMimeType,temperature,thinkingConfig,
        maxOutputTokens:Number.isInteger(maxOutputTokens)&&maxOutputTokens>0?Math.min(maxOutputTokens,4096):4096}}}
  }
}
async function readInput(req){
  if(!/^application\/json(?:;\s*charset=utf-8)?$/i.test(req.headers['content-type']||''))return {status:415}
  if(Number(req.headers['content-length']||0)>max)return {status:413}
  const buffers=[];let size=0
  for await(const b of req){
    size+=b.length
    if(size>max)return {status:413}
    buffers.push(b)
  }
  try{return {data:JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(buffers,size)))}}
  catch{return {status:400}}
}
function cleanError(status, info, model){
  const error=info?.error
  const raw=typeof error?.message==='string'?error.message:''
  const details=Array.isArray(error?.details)?error.details:[]
  const codes=[error?.reason,error?.status,...details.map(x=>x?.reason)].filter(s=>typeof s==='string')
  const parts=details.flatMap(x=>Array.isArray(x?.violations)?x.violations:[])
  const global=parts.some(p=>/spend|per.account|billingaccount/i.test(p?.quotaId||''))
  const scope=status===429?(global?'global':model&&parts.length&&parts.every(x=>x?.quotaDimensions?.model===model)?'model':'project'):undefined
  let reason
  if(/API_KEY_INVALID|API key not valid/i.test(raw)||codes.some(x=>x==='UNAUTHENTICATED'||/^API_KEY_/.test(x)))reason='key'
  else if(status===400&&(/\b(?:user|caller|request)\s+(?:location|region|country)\s+is\s+(?:not supported|unsupported)\b|\b(?:api|model|service)\s+(?:use\s+)?is\s+not\s+(?:available|supported)\s+(?:in|from)\s+(?:your|this|the caller['’]s)\s+(?:location|region|country)\b/i.test(raw)||codes.some(x=>/^(?:(?:USER_|CALLER_|API_)?(?:LOCATION|REGION|COUNTRY)_NOT_SUPPORTED|UNSUPPORTED_(?:LOCATION|REGION|COUNTRY)|GEO(?:GRAPHIC)?_RESTRICTION)$/.test(x))))reason='region'
  else if(codes.some(x=>/^BILLING_(?:DISABLED|NOT_ENABLED|REQUIRED)$/.test(x))||/billing (?:must be enabled|is not enabled|is disabled|is required)/i.test(raw))reason='billing'
  else if(status===429)reason='quota'
  else if(status===403)reason='permission'
  else if(status===404)reason='model'
  const retry=details.find(x=>typeof x?.retryDelay==='string'&&/^\d+(?:\.\d+)?s$/.test(x.retryDelay))?.retryDelay
  return {error:{message:reason==='key'?'API_KEY_INVALID':'Provider request failed',reason,quotaScope:scope,details:retry?[{retryDelay:retry}]:[]}}
}
function retrySeconds(up, clean) {
  const header=up.headers.get('Retry-After')
  const secs=header&&/^\d+$/.test(header)?Number(header):Math.ceil((Date.parse(header)-Date.now())/1000)
  const detail=parseFloat(clean.error.details?.[0]?.retryDelay)
  const all=[secs,detail].filter(x=>Number.isFinite(x)&&x>=0)
  return all.length?Math.max(1,Math.ceil(Math.max(...all))):60
}
export function blockedBy(credential,operation) {
  return ['global',credential.group,credential.group+':'+operation.model]
    .map(k=>cooldowns.get(k)).filter(Boolean).sort((a,b)=>b.until-a.until)[0]
}
function hold(credential,operation,scope,delay) {
  const k=scope==='global'?'global':scope==='model'?credential.group+':'+operation.model:credential.group
  const until=Date.now()+delay*1000
  if((cooldowns.get(k)?.until||0)<until)cooldowns.set(k,{until,scope})
}
export async function gateway(req,res,send,authorised) {
  if(req.method!=='POST')return send(res,405,{error:{message:'Method not allowed'}})
  if(!authorised(req))return send(res,403,{error:{message:'Gateway authorization required'}})
  const now=Date.now()
  if(now>=minute){minute=now+60_000;requests=0;for(const [k,v] of cooldowns)if(v.until<=now)cooldowns.delete(k)}
  if(++requests>150||pending>=12)return send(res,429,{error:{message:'Gateway rate limit',quotaScope:'global'}},{'Retry-After':'60'})
  pending++
  const id=randomUUID(),controller=new AbortController()
  const stop=()=>controller.abort()
  res.once('close',stop)
  const timeout=setTimeout(stop,50_000)
  let op,status,reason
  try {
    const loaded=await readInput(req)
    if(loaded.status)return send(res,loaded.status,{error:{message:'Invalid gateway request'}})
    const input=loaded.data
    op=validate(input)
    if(!op)return send(res,403,{error:{message:'Operation not allowed'}})
    const credential=loadKeys()[input.slot-1]
    if(!credential)return send(res,401,{error:{message:'API_KEY_INVALID',reason:'key'}})
    const holdState=blockedBy(credential,op)
    if(holdState?.until>Date.now()){
      status=429;reason='cooldown'
      return send(res,status,{error:{message:'Provider cooldown',reason:'quota',quotaScope:holdState.scope}},
        {'Retry-After':String(Math.ceil((holdState.until-Date.now())/1000)),'X-Speakly-Gateway-Id':id})
    }
    const response=await fetch(GOOGLE+op.route,{method:op.method,redirect:'manual',signal:controller.signal,
      headers:{'x-goog-api-key':credential.key,...(op.data?{'Content-Type':'application/json'}:{})},body:op.data?JSON.stringify(op.data):undefined})
    status=response.status
    if(status>=300&&status<400){status=502;reason='redirect';return send(res,status,{error:{message:'Provider unavailable'}})}
    const result=await response.text()
    let data
    try{data=JSON.parse(result)}catch{}
    if(!response.ok){
      const safe=cleanError(status,data,op.model)
      reason=safe.error.reason||'http'
      const headers={'X-Speakly-Gateway-Id':id}
      if(status===429){
        const delay=retrySeconds(response,safe)
        hold(credential,op,safe.error.quotaScope,delay)
        headers['Retry-After']=String(delay)
      }
      return send(res,status,safe,headers)
    }
    if(!data||typeof data!=='object'||Array.isArray(data)||loadKeys().some(x=>result.includes(x.key))){
      status=502;reason='decode';return send(res,status,{error:{message:'Provider unavailable'}})
    }
    reason='ok'
    return send(res,200,data,{'X-Speakly-Gateway-Id':id})
  }catch{
    status=controller.signal.aborted?504:502;reason=controller.signal.aborted?'timeout':'network'
    if(!res.destroyed&&!res.headersSent)return send(res,status,{error:{message:'Provider unavailable'}})
  }finally{
    clearTimeout(timeout);res.off('close',stop);pending--
    if(op&&status)console.log(JSON.stringify({event:'speakly.gateway',id,operation:op.op,model:op.model,status,reason,durationMs:Date.now()-now}))
  }
}
