import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { createMobileAPI } from './mobile.mjs';
const fakeAdmin='A'.repeat(43), DAY=86400;
const reply=(status,json,headers={})=>new Response(JSON.stringify(json),{status,headers});
const gem=text=>reply(200,{candidates:[{content:{parts:[{text:'private model deliberation',thought:true},{text}]}}]});
async function fixture(t,opts={}){
  const env={SPEAKLY_MOBILE_ADMIN_TOKEN:fakeAdmin,SPEAKLY_MOBILE_TESTERS:'owner:1,test-1:2',GEMINI_API_KEY:'test-synthetic-gemini',...opts.env};
  let when=1_800_000_000;const calls=[];
  const deps={env,now:()=>when,fetcher:async(url,o)=>{calls.push({url,o});return opts.up?opts.up(url,o):gem('example answer');}};
  let api=createMobileAPI(deps); const server=createServer((req,res)=>api(req,res,(r,status,body,headers={})=>{
    r.writeHead(status,{'content-type':'application/json','cache-control':'no-store',...headers});r.end(JSON.stringify(body));
  }));
  await new Promise((ok,no)=>server.once('error',no).listen(0,'127.0.0.1',ok));
  t.after(()=>new Promise(ok=>{server.close(ok);server.closeAllConnections();}));
  const base='http://127.0.0.1:'+server.address().port+'/v1/mobile/';
  const post=async(route,body={},token,properties={})=>{
    const r=await fetch(base+route,{method:'POST',redirect:'error',headers:{'content-type':'application/json',...(token?{authorization:'Bearer '+token}:{})},body:JSON.stringify(body),...properties});
    return {status:r.status,body:await r.json(),headers:r.headers};
  };
  const invite=async who=>(await post('invites',{tester:who||'owner'},fakeAdmin)).body.code;
  const open=async (who)=>{const code=await invite(who); return (await post('session',{code})).body;};
  return {post,env,open,invite,calls,time:n=>{when+=n;},restart:()=>{api=createMobileAPI(deps);}};
}
const textBody={system:'Practise English.',user:'An adult tester wants a greeting.',allowGroq:false};
test('routes fail closed and legacy credentials/anonymous clients cannot reach either provider',async t=>{
  let x=await fixture(t,{env:{SPEAKLY_MOBILE_ADMIN_TOKEN:''}});
  assert.equal((await x.post('text',textBody)).status,503);
  x.env.SPEAKLY_MOBILE_ADMIN_TOKEN=fakeAdmin;
  assert.equal((await x.post('invites',{tester:'owner'})).status,401);
  assert.equal((await x.post('invites',{tester:'unknown'},fakeAdmin)).status,400);
  assert.equal((await x.post('text',textBody,fakeAdmin)).status,401);
  assert.equal((await x.post('recording',{audio:'example audio'})).status,404);
  assert.equal(x.calls.length,0);
});
test('one-tap invite can be redeemed only once, second issue invalidates first; expiry and restart fail closed',async t=>{
  const x=await fixture(t),a=await x.invite(),b=await x.invite();
  assert.match(b,/^[A-Za-z0-9_-]{43}$/);
  assert.equal((await x.post('session',{code:a})).status,401);
  const two=await Promise.all([x.post('session',{code:b}),x.post('session',{code:b})]);assert.deepEqual(two.map(r=>r.status).sort(),[200,401]);
  const c=await x.invite(); x.time(DAY+1);assert.equal((await x.post('session',{code:c})).status,401);
  const d=await x.invite(); x.restart();assert.equal((await x.post('session',{code:d})).status,401);
});
test('access and refresh scopes, fixed refresh horizon, stateless restart, per-tester revocation',async t=>{
  const x=await fixture(t),a=await x.open(),b=await x.open('test-1');
  assert.equal(a.expiresAt,1_800_000_000+900);assert.equal(a.refreshExpiresAt,1_800_000_000+7*DAY);
  assert.equal((await x.post('text',textBody,a.refreshToken)).status,401);assert.equal((await x.post('refresh',{},a.token)).status,401);
  x.restart();assert.equal((await x.post('text',textBody,a.token)).status,200);
  x.time(901);assert.equal((await x.post('text',textBody,a.token)).status,401);
  const renewed=await x.post('refresh',{},a.refreshToken);assert.equal(renewed.status,200);assert.ok(renewed.body.expiresAt< a.refreshExpiresAt);
  x.env.SPEAKLY_MOBILE_TESTERS='owner:2,test-1:2';
  assert.equal((await x.post('text',textBody,renewed.body.token)).status,401);assert.equal((await x.post('refresh',{},a.refreshToken)).status,401);
  assert.equal((await x.post('refresh',{},b.refreshToken)).status,200);
  x.time(7*DAY);assert.equal((await x.post('refresh',{},b.refreshToken)).status,401);
});
test('text request is bounded, fixed host/model, does not share administrative or mobile credentials',async t=>{
  const x=await fixture(t),a=await x.open();
  for(const b of [{...textBody,audio:'unexpected'},{...textBody,model:'unsupported'}, {...textBody,allowGroq:'maybe'},{...textBody,user:' '},{...textBody,system:'a'.repeat(48_001)}]){
    assert.equal((await x.post('text',b,a.token)).status,400);
  }
  assert.equal((await x.post('text',{...textBody,user:'x'.repeat(104000)},a.token)).status,413);
  assert.equal(x.calls.length,0);
  const r=await x.post('text',textBody,a.token);assert.deepEqual(r.body,{text:'example answer',provider:'gemini',model:'gemini-3.5-flash-lite'});assert.equal(r.headers.get('cache-control'),'no-store');
  assert.equal(x.calls.length,1);const {url,o}=x.calls[0];
  assert.equal(url,'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent');
  assert.equal(o.redirect,'error');assert.equal(o.headers['x-goog-api-key'],'test-synthetic-gemini');assert.equal(o.headers.Authorization,undefined);
  assert.ok(!o.body.includes(a.token)&&!o.body.includes(fakeAdmin));assert.equal(JSON.parse(o.body).contents[0].parts[0].text,textBody.user);
});
test('optional Groq is never called without affirmative consent; absent optional key preserves first result',async t=>{
  const x=await fixture(t,{up:url=>url.startsWith('https://api.groq.com')?reply(200,{choices:[{message:{content:'fallback answer'}}]}):reply(503,{privateProviderDetail:'not public'})});
  const a=await x.open();let r=await x.post('text',{...textBody,allowGroq:true},a.token);
  assert.equal(r.status,502);assert.equal(x.calls.length,1);
  x.env.GROQ_API_KEY_1='test-synthetic-groq';r=await x.post('text',textBody,a.token);assert.equal(r.status,502);assert.equal(x.calls.length,2);
  r=await x.post('text',{...textBody,allowGroq:true},a.token);assert.equal(r.status,200);assert.deepEqual(r.body,{text:'fallback answer',provider:'groq',model:'qwen/qwen3.8-27b'});
  assert.equal(x.calls[3].url,'https://api.groq.com/openai/v1/chat/completions');assert.equal(x.calls[3].o.headers.Authorization,'Bearer test-synthetic-groq');
});
test('no provider policy retry or upstream message/secret disclosure',async t=>{
  const x=await fixture(t,{env:{GROQ_API_KEY:'test-synthetic-groq'},up:()=>reply(403,{error:{message:'sensitive detail'}})});
  const a=await x.open();const r=await x.post('text',{...textBody,allowGroq:true},a.token);
  assert.equal(r.status,503);assert.deepEqual(r.body,{error:'provider_rejected'});assert.equal(x.calls.length,1);
  const y=await fixture(t,{up:()=>gem('test-synthetic-gemini')});const b=await y.open();assert.equal((await y.post('text',textBody,b.token)).body.error,'invalid_response');
});
test('per-tester rate limits return Retry-After without provider call; native mode has no audio route',async t=>{
  const x=await fixture(t),a=await x.open();
  for(let i=0;i<8;i++)assert.equal((await x.post('text',textBody,a.token)).status,200);
  const r=await x.post('text',textBody,a.token);assert.equal(r.status,429);assert.equal(r.headers.get('retry-after'),'60');assert.equal(x.calls.length,8);
  const other=await x.open('test-1');assert.equal((await x.post('text',textBody,other.token)).status,200);
  assert.equal((await x.post('live',textBody,a.token)).status,404);
  x.time(61);assert.equal((await x.post('text',textBody,a.token)).status,200);
});
