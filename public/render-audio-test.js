const by=id=>document.getElementById(id)
const [panel,setup,signin,record,stop,file,preview,send,cancel,status,transcript]=['panel','setup','signin','record','stop','file','preview','send','cancel','status','transcript'].map(by)
let active=null, take=null, url='', converter=false, pending=null, stream=null, stopper=0
const refresh=()=>{
  record.disabled=Boolean(active||converter||pending)||!navigator.mediaDevices?.getUserMedia||!window.MediaRecorder
  file.disabled=Boolean(active||converter||pending)
  stop.disabled=active?.state!=='recording'
  send.disabled=!take||Boolean(active||converter||pending)
  cancel.disabled=!pending
}
function release(){
  clearTimeout(stopper)
  stream?.getTracks().forEach(track=>track.stop())
  stream=null
}
addEventListener('pagehide',()=>{
  release()
  if(url) URL.revokeObjectURL(url)
  pending?.abort()
})
function wav16(samples) {
  const b=new ArrayBuffer(44+samples.length*2),v=new DataView(b)
  for(const [offset,tag] of [[0,'RIFF'],[8,'WAVEfmt '],[36,'data']]) {
    for(let j=0;j<tag.length;j++)v.setUint8(offset+j,tag.charCodeAt(j))
  }
  for(const [offset,n] of [[4,b.byteLength-8],[16,16],[24,16000],[28,32000],[40,samples.length*2]])v.setUint32(offset,n,true)
  for(const [offset,n] of [[20,1],[22,1],[32,2],[34,16]])v.setUint16(offset,n,true)
  for(let i=0;i<samples.length;i++){const n=Math.max(-1,Math.min(1,samples[i]));v.setInt16(44+i*2,Math.round(n*(n<0?32768:32767)),true)}
  return new Blob([b],{type:'audio/wav'})
}
async function load(blob,recorded=false) {
  converter=true;refresh()
  status.textContent='Đang chuẩn bị âm thanh…'
  try{
    if(!blob?.size||blob.size>15*1024*1024) throw Error('Tệp rỗng hoặc lớn hơn 15 MB.')
    const context=new OfflineAudioContext(1,16000,16000)
    const decoded=await context.decodeAudioData(await blob.arrayBuffer())
    if(decoded.duration<0.1||(!recorded&&decoded.duration>25)) throw Error('Chọn âm thanh dài từ 0,1 đến 25 giây.')
    const length=Math.min(400000,decoded.length),mono=new Float32Array(length)
    for(let channel=0;channel<decoded.numberOfChannels;channel++){
      const data=decoded.getChannelData(channel)
      for(let i=0;i<length;i++)mono[i]+=data[i]/decoded.numberOfChannels
    }
    const next=wav16(mono)
    if(url)URL.revokeObjectURL(url)
    take=next;url=URL.createObjectURL(next);preview.src=url;preview.hidden=false
    transcript.textContent=''
    status.textContent='Sẵn sàng · '+(length/16000).toFixed(1)+' giây'
  } catch(e) {
    status.textContent=(e instanceof DOMException?'Không đọc được định dạng này. Thử tệp WAV hoặc MP3.':e.message)+(take?' Bản trước vẫn còn.':'')
  } finally {converter=false;refresh()}
}
record.onclick=async()=>{
  converter=true;refresh()
  try{
    stream=await navigator.mediaDevices.getUserMedia({audio:true})
    const rec=new MediaRecorder(stream), chunks=[]
    rec.ondataavailable=e=>{if(e.data.size)chunks.push(e.data)}
    rec.onstop=()=>{
      active=null;release()
      void load(new Blob(chunks,{type:rec.mimeType}),true)
    }
    rec.onerror=()=>{active=null;release();status.textContent='Không thể thu từ mic. Bạn có thể chọn một tệp âm thanh.';refresh()}
    rec.start();active=rec
    stopper=setTimeout(()=>{if(rec.state==='recording')rec.stop()},24900)
    status.textContent='Đang thu… Tự dừng sau 25 giây.'
  }catch{release();status.textContent='Không mở được mic. Bạn có thể chọn một tệp âm thanh.'}
  finally{converter=false;refresh()}
}
stop.onclick=()=>{if(active?.state==='recording'){active.stop();stop.disabled=true}}
file.onchange=()=>{const selected=file.files?.[0];file.value='';if(selected)void load(selected)}
cancel.onclick=()=>pending?.abort()
const errors={region:'Google từ chối khu vực từ Render.',quota:'Gemini đã hết lượt hoặc giới hạn tốc độ.',key:'Google không chấp nhận key trên Render.',permission:'Key không có quyền gọi model.',unavailable:'Render hoặc Gemini đang bận. Thử lại sau.',timeout:'Hết thời gian chờ. Bản thu vẫn còn.',network:'Không kết nối được Render.',cooldown:'Vừa gửi một lượt. Chờ 10 giây rồi thử lại.',owner_required:'Hãy đăng nhập lại bằng tài khoản chủ site.',canary_not_configured:'Bản thử chưa được cấu hình.',audio_too_large:'Bản ghi dài hơn giới hạn.',invalid_audio:'Bản ghi không hợp lệ.',empty:'Google không trả bản chép lời.'}
send.onclick=async()=>{
  if(!take||pending)return
  pending=new AbortController();refresh()
  status.textContent='Đang gửi qua Render… Lượt đầu có thể chậm nếu máy chủ đang ngủ.'
  transcript.textContent=''
  try{
    const r=await fetch('/__speakly/diagnostics/render-audio',{method:'POST',headers:{'Content-Type':'audio/wav','X-Speakly':'personal'},body:take,signal:pending.signal,credentials:'same-origin',redirect:'error'})
    const data=await r.json()
    const detail=[data.status?'Google HTTP '+data.status:null,data.requestId?'Mã đối chiếu: '+data.requestId:null].filter(Boolean).join(' · ')
    if(!r.ok||data.reason!=='ok'||!data.transcript){status.textContent=(errors[data.reason||data.error]||'Không chép lời được.')+(detail?' '+detail:'');return}
    transcript.textContent=data.transcript
    status.textContent='Đã chép lời qua Render Singapore · '+detail
  }catch(e){status.textContent=e.name==='AbortError'?'Đã dừng chờ; lượt đã gửi đi có thể vẫn hoàn tất. Bản thu vẫn còn.':'Không kết nối được. Bản thu vẫn còn.'}
  finally{pending=null;refresh()}
}
try{
  const r=await fetch('/__speakly/diagnostics/audio',{credentials:'same-origin',cache:'no-store',redirect:'error'})
  if(r.status===403){signin.hidden=false;throw Error('Cần đăng nhập bằng tài khoản chủ Speakly.')}
  if(!r.ok)throw Error('Không kiểm tra được quyền. Hãy tải lại trang.')
  setup.hidden=true;panel.hidden=false;refresh()
}catch(e){setup.textContent=e.message}
