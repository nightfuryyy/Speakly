// Private, single-instance, text-only beta. No request/response/session logging.
import { createHash, createHmac, hkdfSync, randomBytes, timingSafeEqual } from 'node:crypto';

const BASE = '/v1/mobile/', MIN = 60, DAY = 86_400, MB = 1024 * 1024;
const ID = /^[A-Za-z0-9_-]{1,40}$/, SECRET = /^[A-Za-z0-9_-]{43,86}$/;
const MODELS = ['gemini-3.5-flash-lite','gemini-3.6-flash','gemini-3.8-flash','gemini-3.1-flash-lite','gemini-4-hydrogen'];
const GROQ = 'qwen/qwen3.8-27b';
const tok = () => randomBytes(32).toString('base64url');
const hash = s => createHash('sha256').update(s).digest('hex');
const equal = (a,b) => typeof a === 'string' && typeof b === 'string' && Buffer.byteLength(a) === Buffer.byteLength(b) && timingSafeEqual(Buffer.from(a),Buffer.from(b));
const exact = (o,keys) => !!o && typeof o === 'object' && !Array.isArray(o) && Object.keys(o).length === keys.length && keys.every(k => Object.hasOwn(o,k));
const bearer = req => /^Bearer ([A-Za-z0-9_.-]{1,512})$/i.exec(req.headers.authorization ?? '')?.[1] ?? '';
class Stop extends Error { constructor(status, code, retry=0) { super(code); this.status=status; this.code=code; this.retry=retry; } }
const stop = (s,c,r=0) => { throw new Stop(s,c,r); };
async function input(req,limit){
  if (!/^application\/json(?:;\s*charset=utf-8)?$/i.test(req.headers['content-type'] ?? '') || req.headers['content-encoding']) stop(415,'json_required');
  if (Number(req.headers['content-length'] ?? 0) > limit) stop(413,'too_large');
  const chunks=[]; let size=0;
  for await (const part of req) { size+=part.length; if(size>limit) stop(413,'too_large'); chunks.push(part); }
  try { return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(chunks,size))); } catch { stop(400,'invalid_request'); }
}
async function result(response){
  if (!response.ok) { await response.body?.cancel(); const s=response.status;
    if(s===429) { const retry=response.headers.get('retry-after'); const n=/^\d+$/.test(retry ?? '')?Number(retry):Math.ceil((Date.parse(retry)-Date.now())/1000); stop(429,'provider_busy', Number.isFinite(n)?Math.max(1,Math.min(86400,n)):60); }
    // Never retry policy/authorization failures at another provider.
    stop(s>=500?502:503,s>=500?'provider_temporarily_unavailable':'provider_rejected');
  }
  const reader=response.body?.getReader(); if(!reader) stop(502,'invalid_response');
  let size=0; const out=[];
  for(;;){const {done,value}=await reader.read();if(done)break;if((size+=value.byteLength)>MB){await reader.cancel();stop(502,'invalid_response');}out.push(value);}
  try { return JSON.parse(Buffer.concat(out,size).toString('utf8')); } catch { stop(502,'invalid_response'); }
}
export function createMobileAPI({env=process.env, fetcher=globalThis.fetch, now=()=>Math.floor(Date.now()/1000)}={}){
  const invites=new Map(), quotas=new Map();
  let inflight=0;
  function config(){
    const admin=env.SPEAKLY_MOBILE_ADMIN_TOKEN??'', list=(env.SPEAKLY_MOBILE_TESTERS??'').trim();
    if(!SECRET.test(admin)||!list||list.length>2000) stop(503,'not_configured');
    const testers=new Map();
    for(const pair of list.split(',')){
      const m=/^([A-Za-z0-9_-]{1,40}):([1-9]\d{0,7})$/.exec(pair.trim());
      if(!m||testers.has(m[1])||testers.size>=24)stop(503,'not_configured');testers.set(m[1],m[2]);
    }
    const key=hkdfSync('sha256',Buffer.from(admin),Buffer.from('speakly-private-beta/v1'),Buffer.from('scoped-session-mac'),32);
    return {admin,testers,key};
  }
  function quota(key,max,secs){
    const t=now();
    // Keys consist only of enumerated labels/admitted tester identifiers.
    for(const [k,v] of quotas) if(v.end<=t) quotas.delete(k);
    let b=quotas.get(key);if(!b){b={end:t+secs,n:0};quotas.set(key,b);}
    if(b.n>=max) stop(429,'rate_limited',b.end-t);b.n++;
  }
  function sign(cfg,kind,id,exp){
    const d=[kind,id,cfg.testers.get(id),exp,randomBytes(12).toString('base64url')].join('.');
    return d+'.'+createHmac('sha256',cfg.key).update(d).digest('base64url');
  }
  function verify(cfg,kind,b){
    const parts=b.split('.');
    if(parts.length!==6)stop(401,'not_authorized');
    const [type,id,rev,exp,nonce,mac]=parts;
    if(type!==kind||!ID.test(id)||cfg.testers.get(id)!==rev||!/^\d{1,12}$/.test(exp)||Number(exp)<=now()||
       !/^[A-Za-z0-9_-]{16}$/.test(nonce)||!/^[A-Za-z0-9_-]{43}$/.test(mac)||
       !equal(mac,createHmac('sha256',cfg.key).update(parts.slice(0,5).join('.')).digest('base64url')))stop(401,'not_authorized');
    return {id,exp:Number(exp)};
  }
  const access=(cfg,id,deadline)=>{ const expiresAt=Math.min(now()+15*MIN,deadline); return {token:sign(cfg,'a',id,expiresAt),expiresAt}; };
  const keyFor = prefix => { for(const suffix of ['_1','','_2','_3','_4','_5','_6','_7','_8']){const k=env[prefix+suffix]?.trim();if(k)return k;} return ''; };
  async function generate(provider,b,signal,cfg){
    const gem=provider==='gemini', model=gem?(env.SPEAKLY_MOBILE_GEMINI_MODEL || MODELS[0]):GROQ;
    if(gem&&!MODELS.includes(model))stop(503,'not_configured');
    const key=keyFor(gem?'GEMINI_API_KEY':'GROQ_API_KEY');
    if(!key)stop(503,'provider_not_configured');
    const url=gem?'https://generativelanguage.googleapis.com/v1beta/models/'+model+':generateContent':'https://api.groq.com/openai/v1/chat/completions';
    const data=gem?{...(b.system.trim()?{systemInstruction:{parts:[{text:b.system}]}}:{}),contents:[{role:'user',parts:[{text:b.user}]}],generationConfig:{temperature:0.3,maxOutputTokens:4096}}:
      {model,messages:[...(b.system.trim()?[{role:'system',content:b.system}]:[]),{role:'user',content:b.user}],temperature:0.3,max_completion_tokens:4096};
    let up;
    try{up=await fetcher(url,{method:'POST',redirect:'error',signal,headers:{'Content-Type':'application/json',...(gem?{'x-goog-api-key':key}:{Authorization:'Bearer '+key})},body:JSON.stringify(data)});}
    catch{stop(signal.aborted?504:502,signal.aborted?'timeout':'provider_temporarily_unavailable');}
    const j=await result(up), raw=gem?j?.candidates?.[0]?.content?.parts?.filter(p=>p && !p.thought && typeof p.text==='string').map(p=>p.text).join(''):j?.choices?.[0]?.message?.content;
    if(typeof raw!=='string'||!raw.trim()||Buffer.byteLength(raw)>64*1024||[key,cfg.admin].some(secret=>raw.includes(secret)))stop(502,'invalid_response');
    return {text:raw.trim(),provider,model};
  }
  return async function mobile(req,res,send){
    try{
      if(req.method!=='POST')stop(405,'method');
      const route=req.url?.slice(BASE.length);
      if(!['invites','session','refresh','text'].includes(route))stop(404,'not_found');
      const cfg=config();
      if(route==='invites'){
        if(!equal(bearer(req),cfg.admin))stop(401,'not_authorized');
        const b=await input(req,256);
        if(!exact(b,['tester'])||typeof b.tester!=='string'||!cfg.testers.has(b.tester))stop(400,'invalid_tester');
        quota('issue',48,3600);
        for(const [k,v] of invites)if(v.id===b.tester||v.end<=now())invites.delete(k);
        const code=tok(),expiresAt=now()+DAY;
        invites.set(hash(code),{id:b.tester,rev:cfg.testers.get(b.tester),end:expiresAt});
        return send(res,201,{code,expiresAt});
      }
      if(route==='session'){
        quota('redeem',120,MIN);
        const b=await input(req,256);
        if(!exact(b,['code'])||typeof b.code!=='string'||!/^[A-Za-z0-9_-]{43}$/.test(b.code))stop(400,'invalid_request');
        const k=hash(b.code),i=invites.get(k);invites.delete(k);
        if(!i||i.end<=now()||cfg.testers.get(i.id)!==i.rev)stop(401,'not_authorized');
        const refreshExpiresAt=now()+7*DAY;
        return send(res,200,{...access(cfg,i.id,refreshExpiresAt),refreshToken:sign(cfg,'r',i.id,refreshExpiresAt),refreshExpiresAt});
      }
      if(route==='refresh'){
        const {id,exp}=verify(cfg,'r',bearer(req));
        if(!exact(await input(req,64),[]))stop(400,'invalid_request');
        quota('refresh:'+id,12,MIN);
        return send(res,200,access(cfg,id,exp));
      }
      const {id}=verify(cfg,'a',bearer(req));
      const b=await input(req,100*1024);
      if(!exact(b,['system','user','allowGroq'])||typeof b.system!=='string'||typeof b.user!=='string'||!b.user.trim()||
         Buffer.byteLength(b.system)>48_000||Buffer.byteLength(b.user)>48_000||typeof b.allowGroq!=='boolean')stop(400,'invalid_request');
      if(inflight>=3) stop(429,'busy',10);
      quota('all-minute',20,MIN);quota('user-minute:'+id,8,MIN);quota('all-day',200,DAY);quota('user-day:'+id,60,DAY);
      const ac=new AbortController(), cancel=()=>ac.abort(), timeout=setTimeout(cancel,40_000);
      res.once('close',cancel);inflight++;
      try{
        let data;
        try{data=await generate('gemini',b,ac.signal,cfg);}
        catch(e){
          if(!b.allowGroq||!keyFor('GROQ_API_KEY')||ac.signal.aborted||!['provider_temporarily_unavailable','provider_busy','provider_not_configured'].includes(e.code))throw e;
          data=await generate('groq',b,ac.signal,cfg);
        }
        return send(res,200,data);
      }finally{inflight--;clearTimeout(timeout);res.off('close',cancel);}
    }catch(e){
      if(!res.destroyed&&!res.headersSent)return send(res,e instanceof Stop?e.status:502,{error:e instanceof Stop?e.code:'unavailable'},e.retry?{'Retry-After':String(e.retry)}:{});
    }
  };
}
