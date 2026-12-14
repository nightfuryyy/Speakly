import { randomBytes, randomUUID } from 'node:crypto'
import ws from './ws.cjs'
import { loadKeys, blockedBy } from './gateway.mjs'

const {WebSocket, WebSocketServer}=ws
const origin='https://speakly-redesign.vigilanthibiscus32.chatgpt.site'
const model='gemini-transcribe-live-1'
const modelOperation={model}
const tickets=new Map()
let openSockets=0
const protocols='speakly-live'
const setup={setup:{model:'models/'+model,generationConfig:{responseModalities:['TEXT']},
  inputAudioTranscription:{languageCodes:['en-US']}}}
export async function liveTicket(req,res,send,authorised) {
  if(req.method!=='POST'||!authorised(req))return send(res,403,{error:{message:'Gateway authorization required'}})
  if(!/^application\/json(?:;\s*charset=utf-8)?$/i.test(req.headers['content-type']||'')||
      Number(req.headers['content-length']||0)>256)return send(res,415,{error:{message:'Expected live slot'}})
  const buffers=[];let count=0
  for await(const chunk of req) {
    count+=chunk.length
    if(count>256)return send(res,413,{error:{message:'Too large'}})
    buffers.push(chunk)
  }
  let slot
  try {slot=JSON.parse(Buffer.concat(buffers,count)).slot}catch{return send(res,400,{error:{message:'Invalid slot'}})}
  const key=Number.isInteger(slot)&&slot>=1&&slot<=8?loadKeys()[slot-1]:null
  if(!key)return send(res,401,{error:{message:'API_KEY_INVALID',reason:'key'}})
  const now=Date.now()
  for(const [id,value] of tickets)if(value.until<=now)tickets.delete(id)
  const hold=blockedBy(key,modelOperation)
  if (hold?.until>now)return send(res,429,{error:{message:'Provider cooldown',reason:'quota',quotaScope:hold.scope}},{'Retry-After':String(Math.ceil((hold.until-now)/1000))})
  if(tickets.size>=30||openSockets>=6)return send(res,429,{error:{message:'Live temporarily full',quotaScope:'global'}},{'Retry-After':'60'})
  const id=randomBytes(24).toString('hex')
  tickets.set(id,{key:key.key,until:now+60_000})
  return send(res,200,{liveTicket:id})
}
function reject(s,status='403 Forbidden') {
  s.end('HTTP/1.1 '+status+'\r\nContent-Length: 0\r\nConnection: close\r\n\r\n')
}
export function installLive(server) {
  const downstream=new WebSocketServer({noServer:true,maxPayload:24000,perMessageDeflate:false,
    handleProtocols:set=>set.has(protocols)?protocols:false})
  server.on('upgrade',(req,socket,head)=>{
    if(req.url!=='/live'||req.headers.origin!==origin||openSockets>=6)return reject(socket)
    const p=String(req.headers['sec-websocket-protocol']||'').split(',').map(x=>x.trim())
    if(p.length!==2||p[0]!==protocols||! /^[a-f0-9]{48}$/.test(p[1]))return reject(socket)
    const ticket=tickets.get(p[1])
    if(!ticket||ticket.until<=Date.now())return reject(socket)
    tickets.delete(p[1])
    downstream.handleUpgrade(req,socket,head,(client)=>session(client,ticket.key))
  })
}
function session(client,key) {
  openSockets++
  const id=randomUUID(),started=Date.now()
  let upstream,closed=false,ready=false,hasText=false,bytes=0,frames=0,end=false
  let timer=setTimeout(()=>finish('setup_timeout'),12000)
  function finish(reason,code=1011) {
    if(closed)return
    closed=true;openSockets--;clearTimeout(timer)
    try{if(upstream?.readyState===WebSocket.OPEN)upstream.close(1000);else if(upstream?.readyState===WebSocket.CONNECTING)upstream.terminate()}catch{}
    try{if(client.readyState===WebSocket.OPEN)client.close(code)}catch{}
    console.log(JSON.stringify({event:'speakly.gateway_live',id,model,reason,ready,hasText,durationMs:Date.now()-started}))
  }
  client.on('error',()=>finish('client_error'))
  client.on('close',()=>finish('client_closed',1000))
  try {
    const url='wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent?key='+encodeURIComponent(key)
    upstream=new WebSocket(url,{handshakeTimeout:10000,maxPayload:512*1024,perMessageDeflate:false,followRedirects:false})
  }catch{return finish('connection')}
  upstream.on('open',()=>upstream.send(JSON.stringify(setup)))
  upstream.on('unexpected-response',(_rq,res)=>{res.resume();finish('google_http_'+res.statusCode)})
  upstream.on('error',()=>finish('google_network'))
  upstream.on('close',code=>finish('google_close_'+code,1000))
  upstream.on('message',buf=>{
    let m
    try{m=JSON.parse(buf)}catch{return finish('decode')}
    if(m.error)return finish('google_error')
    if(closed||client.readyState!==WebSocket.OPEN)return
    if(m.setupComplete&&!ready){
      ready=true;clearTimeout(timer);timer=setTimeout(()=>finish('session_limit',1000),120000)
      client.send(JSON.stringify({setupComplete:{}}))
    }
    const sc=m.serverContent
    if(!sc)return
    const pick=x=>typeof x?.text==='string'&&!x.text.includes(key)?{text:x.text.slice(0,6000)}:undefined
    const inputTranscription=pick(sc.inputTranscription),interimInputTranscription=pick(sc.interimInputTranscription)
    if(inputTranscription||interimInputTranscription){
      hasText=true
      if(client.bufferedAmount>128000)return finish('client_backpressure')
      client.send(JSON.stringify({serverContent:{inputTranscription,interimInputTranscription}}))
    }
  })
  client.on('message',(raw,isBinary)=>{
    if(isBinary||++frames>6000)return finish('invalid_frame',1008)
    let parsed
    try{parsed=JSON.parse(raw)}catch{return finish('invalid_frame',1008)}
    if(parsed?.setup&&!parsed.realtimeInput)return // Setup is pinned on the server.
    const input=parsed?.realtimeInput
    if(!input||!ready||end||upstream.readyState!==WebSocket.OPEN)return finish('invalid_frame',1008)
    if(upstream.bufferedAmount>512000)return finish('google_backpressure')
    if(input.audioStreamEnd===true){end=true;upstream.send(JSON.stringify({realtimeInput:{audioStreamEnd:true}}));return}
    const data=input.audio?.data
    if(input.audio?.mimeType!=='audio/pcm;rate=16000'||typeof data!=='string'||data.length>18000||
      !/^[A-Za-z0-9+/]+={0,2}$/.test(data)||data.length%4!==0)return finish('invalid_audio',1008)
    bytes+=Math.ceil(data.length*3/4)
    if(bytes>3845000)return finish('audio_limit',1008)
    upstream.send(JSON.stringify({realtimeInput:{audio:{mimeType:'audio/pcm;rate=16000',data}}}))
  })
}
