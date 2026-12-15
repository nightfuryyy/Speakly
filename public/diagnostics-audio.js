const el = id => document.getElementById(id)
const api='/__speakly/diagnostics/audio'
const messages={
 ok:'Có đầu ra',region:'Từ chối khu vực',quota:'Hết hạn mức',billing:'Cần gói hoặc thanh toán',key:'Key bị từ chối',
 permission:'Dự án không có quyền',model:'Model không khả dụng',invalid_request:'Yêu cầu không hợp lệ',
 schema:'Cấu hình không tương thích',no_audio_support:'Không hỗ trợ đầu vào âm thanh',unavailable:'Dịch vụ tạm thời không khả dụng',
 no_output:'Có kết nối, không thấy đầu ra',timeout:'Hết thời gian chờ',websocket_closed:'WebSocket đã đóng',
 diagnostic_cooldown:'Vừa kiểm tra, thử lại sau 2 phút',network_or_fixture:'Lỗi đường gọi hoặc mẫu âm thanh',
 network:'Không gọi được máy chủ Speakly',
}
let inventory, results=[], stopped=false
function option(id,value,label) {
 const o=document.createElement('option');o.value=value;o.textContent=label;el(id).append(o)
}
function row(result) {
 const tr=document.createElement('tr')
 for(const s of [result.model,'#'+result.slot,result.status??'—',messages[result.reason]||result.reason,result.durationMs==null?'—':result.durationMs+' ms',result.requestId||'—']){
   const td=document.createElement('td');td.textContent=s;tr.append(td)
 }
 if(result.reason==='ok') tr.dataset.result='ok'
 el('results').append(tr)
}
async function run() {
 const model=el('model').value, slot=el('slot').value
 const picked=inventory.models.map(x=>x[0]).filter(x=>model==='all'||x===model)
 const slots=Array.from({length:inventory.slots},(_,i)=>i+1).filter(x=>slot==='all'||x===Number(slot))
 const work=slots.flatMap(s=>picked.map(m=>[s,m]))
 results=[];el('results').replaceChildren();stopped=false
 el('run').disabled=el('download').disabled=true
 el('stop').disabled=false
 for(const [slot,model] of work) {
   if(stopped) break
   el('progress').textContent='Đang kiểm tra '+(results.length+1)+'/'+work.length+' · key #'+slot+' · '+model
   let result
   try {
     const response=await fetch(api,{method:'POST',credentials:'same-origin',redirect:'error',
       headers:{'Content-Type':'application/json','x-speakly':'personal'},body:JSON.stringify({slot,model})})
     result=await response.json()
     if(!result.reason) result={...result,status:response.status,reason:result.error||'http'}
   } catch {result={reason:'network'}}
   results.push(result={model,slot,...result});row(result)
 }
 const good=results.filter(r=>r.reason==='ok').length
 el('progress').textContent=(stopped?'Đã dừng · ':'Đã xong · ')+results.length+'/'+work.length+' cặp · '+good+' có đầu ra'
 el('run').disabled=false;el('stop').disabled=true;el('download').disabled=!results.length
}
el('stop').onclick=()=>{stopped=true;el('stop').disabled=true}
el('run').onclick=run
el('download').onclick=()=>{
 const url=URL.createObjectURL(new Blob([JSON.stringify({time:new Date().toISOString(),results},null,2)],{type:'application/json'}))
 const a=document.createElement('a');a.href=url;a.download='speakly-audio-diagnostics.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),3000)
}
el('egress').onclick=async()=>{
 el('egress').disabled=true
 el('egress-result').textContent='Đang đo vị trí IP đường ra qua AWS và GeoJS và gọi Gemini từ cùng Worker…'
 try {
   const r=await fetch('/__speakly/diagnostics/egress',{method:'POST',credentials:'same-origin',redirect:'error',headers:{'x-speakly':'personal'}})
   const v=await r.json()
   if(!r.ok) throw Error(v.error==='diagnostic_cooldown'?'Vừa đo xong. Thử lại sau vài giây.':'Không chạy được phép đo.')
   const ip=v.location || {}
   const why={cloudflare_placeholder:'AWS chỉ thấy IP đại diện dùng chung của Cloudflare',invalid_location_response:'phản hồi vị trí không hợp lệ',unknown_location:'không xác định được quốc gia',rate_limited:'dịch vụ giới hạn lượt',network:'lỗi kết nối',timeout:'hết thời gian',provider_error:'dịch vụ trả lỗi'}
   const loc=ip.reason==='ok'
     ? [ip.city,ip.region,ip.country,ip.org,ip.asn?'AS'+ip.asn:null].filter(Boolean).join(', ')
     : 'chưa xác định ('+(why[ip.reason]||'không có dữ liệu')+(ip.status?' · HTTP '+ip.status:'')+')'
   el('egress-result').textContent='AWS + GeoJS: '+loc+' · Gemini: '+(v.google.status??'—')+' '+(messages[v.google.reason]||v.google.reason)+' · Mã đối chiếu: '+v.requestId+
     '. AWS + GeoJS không xác nhận Google đã nhìn thấy cùng IP.'
 } catch(e) {el('egress-result').textContent=e.message}
 finally {el('egress').disabled=false}
}
try {
 const r=await fetch(api,{redirect:'error',credentials:'same-origin'})
 if(r.status===403){el('signin').hidden=false;throw Error('Chỉ tài khoản chủ site được chạy kiểm tra.')}
 if(!r.ok) throw Error('Không kết nối được tới dịch vụ chẩn đoán.')
 inventory=await r.json()
 for(let i=1;i<=inventory.slots;i++)option('slot',String(i),'Key #'+i)
 for(const [model,mode] of inventory.models)option('model',model,model+(mode==='unsupported'?' (không nhận âm thanh)':''))
 el('access').textContent=inventory.slots+' key Google được cấu hình.'
 el('controls').hidden=false
 if(!inventory.slots) el('run').disabled=true
} catch(e) {el('access').textContent=e.message}
