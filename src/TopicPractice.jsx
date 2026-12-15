import React,{useState} from 'react'

export function TopicPractice({lesson,lang,listen,playing,off}) {
  const t=(vi,en)=>lang==='en'?en:vi
  const items=lesson.payload.items
  const [i,choose]=useState(0)
  const [listenFirst,toggle]=useState(true)
  const [revealed,reveal]=useState(false)
  const pick=n=>{
    off()
    choose(n)
    reveal(false)
  }
  const item=items[i],id='studio-topic-'+i
  const show=!listenFirst||revealed
  return <section className="studioTopic" aria-label={t('Luyện theo danh sách','Practise the list')}>
    <div className="studioFields">
      <label>{t('Chọn mục','Choose an item')}<select value={i} onChange={e=>pick(Number(e.target.value))}>
        {items.map((item,n)=><option key={item.term} value={n}>{n+1}. {listenFirst?t('Mục','Item'):item.term}</option>)}
      </select></label>
      <label className="studioChoice"><input type="checkbox" checked={listenFirst} onChange={e=>{toggle(e.target.checked);reveal(false)}}/>
        <span>{t('Nghe trước, ẩn tiếng Anh','Listen first, hide English')}</span></label>
    </div>
    <strong role="status">{t('Mục','Item')} {i+1}/{items.length}</strong>
    <p>{t('Nghe câu mẫu, đọc theo thành tiếng rồi mở xem nội dung. Bài này không chấm phát âm.','Listen, repeat aloud, then check the text. This exercise does not score pronunciation.')}</p>
    <div className="studioActions">
      <button type="button" className="primary" onClick={()=>listen(id,item.sentence,undefined,1,false,{voice:'device'})}>
        {playing===id?t('Dừng nghe','Stop playback'):t('Nghe câu mẫu','Hear the sentence')}
      </button>
      {listenFirst&&<button type="button" aria-expanded={revealed} onClick={()=>reveal(r=>!r)}>
        {revealed?t('Ẩn nội dung','Hide text'):t('Hiện nội dung','Reveal text')}
      </button>}
    </div>
    {show&&<div className="studioTopicText">
      <h4 lang="en">{item.term}</h4><p lang="vi">{item.meaningVi}</p>
      <p lang="en">{item.sentence}</p>
      <details key={i}><summary>{t('Bản dịch tiếng Việt','Vietnamese translation')}</summary><p lang="vi">{item.sentenceVi}</p></details>
      <button type="button" onClick={()=>listen(id+'-term',item.term,undefined,.9,false,{voice:'device'})}>
        {playing===id+'-term'?t('Dừng nghe','Stop playback'):t('Nghe riêng từ hoặc cụm từ','Hear the word or phrase')}
      </button>
    </div>}
    <div className="studioActions">
      <button type="button" disabled={!i} onClick={()=>pick(i-1)}>{t('Mục trước','Previous item')}</button>
      <button type="button" disabled={i===items.length-1} onClick={()=>pick(i+1)}>{t('Mục tiếp','Next item')}</button>
    </div>
  </section>
}
