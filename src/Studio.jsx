import { IeltsLevelGuide } from './IeltsLevelGuide.jsx'
import { cefrLabel } from './cefrLabel.js'
import React,{useId,useLayoutEffect,useRef,useState} from 'react'
import {useUiLanguage} from './UiLanguage.jsx'
import {TopicPractice} from './TopicPractice.jsx'
import {catalog,levels,topicLimit,studioConfigured,studioGenerate,studioRead,studioSave,studioRemove,studioStorage,studioMemoryLesson} from './studio.js'
import { canUseGroqBackup } from './gemini.js'
import './studio.css'

const local=(lang,vi,en)=>lang==='en'?en:vi

function Translate({text,lang}) {
  return <details className="studioTranslation"><summary>{local(lang,'Bản dịch tiếng Việt','Vietnamese translation')}</summary><p lang="vi">{text}</p></details>
}

function Quiz({questions,lang}) {
  const [checked,setChecked]=useState({})
  const [answers,setAnswers]=useState({})
  const t=(vi,en)=>local(lang,vi,en)
  return <ol className="studioQuiz">{questions.map((q,i)=><li key={i}><fieldset>
    <legend lang="en">{i+1}. {q.question}</legend>
    {q.choices.map((c,j)=><label className="studioChoice" key={j}><input type="radio" name={'studio-q-'+i}
      checked={answers[i]===j} disabled={!!checked[i]} onChange={()=>setAnswers(a=>({...a,[i]:j}))}/><span lang="en">{c}</span></label>)}
    {!checked[i]?<button type="button" disabled={answers[i]==null} onClick={()=>setChecked(a=>({...a,[i]:true}))}>{t('Kiểm tra','Check')}</button>
      :<div role="status"><strong>{answers[i]===q.correct?t('Đúng','Correct'):t('Chưa đúng','Not quite')}</strong>
      <p lang="en">{q.choices[q.correct]} · {q.explanation}</p><Translate text={q.explanationVi} lang={lang}/>
      <button type="button" onClick={()=>{setChecked(a=>({...a,[i]:false}));setAnswers(a=>({...a,[i]:undefined}))}}>{t('Thử lại','Try again')}</button></div>}
  </fieldset></li>)}</ol>
}

function TextPractice({lesson,lang,listen,playing}) {
  const p=lesson.payload
  const t=(vi,en)=>local(lang,vi,en)
  const play=(id,text)=><button type="button" onClick={()=>listen('studio-'+id,text,undefined,1,false,{voice:'device'})}>
    {playing==='studio-'+id?t('Dừng nghe','Stop playback'):t('Nghe mẫu','Hear example')}
  </button>
  if (['reading','quiz','grammar'].includes(lesson.kind)) return <>
    {p.passage&&<><p lang="en">{p.passage}</p><Translate text={p.passageVi} lang={lang}/>{play('passage',p.passage)}</>}
    <Quiz questions={p.questions} lang={lang}/>
  </>
  if (lesson.kind==='vocabulary') return <ul className="studioList">{p.cards.map((c,i)=><li key={i}><strong lang="en">{c.word}</strong>
    <details><summary>{t('Hiện nghĩa và ví dụ','Reveal meaning and example')}</summary><p lang="en">{c.meaning}</p><p lang="vi">{c.meaningVi}</p><p lang="en">{c.example}</p><Translate text={c.exampleVi} lang={lang}/></details>{play('word-'+i,c.word)}</li>)}</ul>
  return <><p lang="en">{p.prompt}</p><Translate text={p.promptVi} lang={lang}/>
    <label>{lesson.kind==='writing'?t('Viết câu trả lời của bạn','Write your answer'):t('Thử nói hoặc viết câu của bạn','Try saying or writing your answer')}<textarea lang="en" maxLength={1200}/></label>
    <details><summary>{t('Hiện câu mẫu và mẹo','Reveal example and tip')}</summary><p lang="en">{p.example}</p>{play('example',p.example)}
    <Translate text={p.exampleVi} lang={lang}/><p lang="en">{p.tip}</p><Translate text={p.tipVi} lang={lang}/></details>
    {lesson.kind==='pronunciation'&&<small>{t('Chỉ dùng giọng đọc của thiết bị để nghe mẫu; bài này không chấm điểm phát âm.','Device speech is for listening; this drill does not score pronunciation.')}</small>}</>
}

export function Studio({settings,listen,off,playing,openSettings,openDialogue,draft,plugins={},sendCompatible}) {
  const lang=useUiLanguage()
  const t=(vi,en)=>local(lang,vi,en)
  const [kind,setKind]=useState(draft?.current?.kind||'speaking')
  const levelGuide=useId()
  const [level,setLevel]=useState(draft?.current?.level||'B1')
  const [topic,setTopic]=useState(draft?.current?.topic||'')
  const [count,setCount]=useState(draft?.current?.count??10)
  const [done,setDone]=useState(0)
  const [lesson,setLesson]=useState(null)
  const [saved,setSaved]=useState(()=>studioRead(studioStorage(),plugins))
  const [session,setSession]=useState([])
  const [persistence,setPersistence]=useState(()=>!!studioStorage())
  const [notice,setNotice]=useState('')
  const [error,setError]=useState('')
  const [audioError,setAudioError]=useState(false)
  const [busy,setBusy]=useState(false)
  const [version,bump]=useState(0)
  const pending=useRef(null)
  const heading=useRef(null)
  const validCount=kind!=='topic'||(Number.isInteger(count)&&count>=1&&count<=topicLimit)
  const ready=studioConfigured(settings)&&(settings.provider!=='compatible'||!!sendCompatible)
  useLayoutEffect(()=>{if (draft) draft.current={kind,level,topic,count}},[draft,kind,level,topic,count])
  useLayoutEffect(()=>{setBusy(false);return()=>{pending.current?.abort();pending.current=null}},[settings,lang])
  useLayoutEffect(()=>{
    const update=()=>{
      const storage=studioStorage()
      if (!storage) setPersistence(false)
      setSaved(studioRead(storage,plugins))
    }
    window.addEventListener('storage',update)
    return ()=>window.removeEventListener('storage',update)
  },[plugins])
  useLayoutEffect(()=>{if(lesson) heading.current?.focus()},[version,lesson])
  const studioListen=(token,text,url,rate,loop,options={})=>{
    setAudioError(false)
    listen(token,text,url,rate,loop,{...options,onFailure:()=>setAudioError(true)})
  }
  const show=item=>{off();setAudioError(false);setError('');setNotice('');setLesson(item);bump(x=>x+1)}
  async function generate(event) {
    event.preventDefault()
    if (!ready||!topic.trim()||!validCount||pending.current) return
    const c=new AbortController()
    pending.current=c;setBusy(true);setDone(0);setError('');setNotice('')
    const timer=setTimeout(()=>c.abort(),kind==='topic'&&count>10?120000:45000)
    try {
      const next=await studioGenerate(settings,{topic,kind,level,count},c.signal,plugins,sendCompatible,n=>{if(pending.current===c&&!c.signal.aborted)setDone(n)})
      if (pending.current===c&&!c.signal.aborted) show(next)
    } catch(e) {
      if (pending.current===c) setError(c.signal.aborted?t('Hết thời gian chờ.','The request timed out.')
        :e instanceof SyntaxError?t('AI chưa trả về bài đúng định dạng. Thử đổi yêu cầu hoặc tạo lại.','AI returned an invalid exercise. Try editing your request or generating again.')
        :e.cause?.status===429?t('Đã hết hạn mức. Thử lại sau.','Rate limit reached. Try again later.')
        :t('Chưa tạo được bài. Kiểm tra kết nối và cài đặt AI.','Could not generate the exercise. Check your connection and AI settings.'))
    } finally {clearTimeout(timer);if(pending.current===c){pending.current=null;setBusy(false)}}
  }
  function cancel() {pending.current?.abort();pending.current=null;setBusy(false)}
  function store() {
    const storage=persistence&&studioStorage()
    try {
      if (storage) {
        const item=studioSave(storage,lesson,plugins)
        setSaved(x=>[item,...x]);setLesson(item);setNotice('saved')
        return
      }
    } catch (err) {
      if (err.message==='capacity') {
        setError(t('Kho bài đã đầy. Hãy xóa một bài cũ trước khi lưu.','Your practice library is full. Delete a saved exercise before saving.'))
        return
      }
      setPersistence(false)
    }
    if (session.length>=30) {
      setError(t('Danh sách bài trong phiên này đã đầy.','Your temporary exercise list is full.'))
      return
    }
    setPersistence(false)
    try {
      const item=studioMemoryLesson(lesson,plugins)
      setSession(x=>[item,...x]);setLesson(item);setNotice('session')
    } catch {
      setError(t('Không lưu được bài này.','Could not save this exercise.'))
    }
  }
  function remove(id) {
    const temporary=session.some(item=>item.id===id)
    if (!window.confirm(temporary?t('Xóa bài tạm khỏi phiên này?','Delete this temporary exercise?')
      :t('Xóa bài đã lưu trên trình duyệt này?','Delete this saved exercise from this browser?'))) return
    try {
      if (temporary) setSession(x=>x.filter(e=>e.id!==id))
      else {
        const storage=studioStorage()
        if (!storage) {setPersistence(false);throw Error('storage')}
        studioRemove(storage,id);setSaved(x=>x.filter(e=>e.id!==id))
      }
      if (lesson?.id===id) setLesson(null)
      setNotice('deleted')
    } catch {setError(t('Không xóa được bài này.','Could not delete the exercise.'))}
  }
  const library=[...session,...saved]
  const modes={...catalog,...plugins}
  const Render=lesson&&Object.hasOwn(plugins,lesson.kind)?plugins[lesson.kind].Component:null
  return <div className="studio">
    <p>{t('Chọn dạng bài, trình độ và chủ đề. AI tạo bài mới để bạn luyện ngay hoặc lưu trên trình duyệt.','Choose a type, level and topic. AI writes a new exercise to practise now or save in this browser.')}</p>
    {openDialogue&&<button type="button" className="keyLink" onClick={openDialogue}>{t('Tạo hội thoại nhập vai','Open the role-play dialogue builder')}</button>}
    <form onSubmit={generate}>
      <div className="studioFields"><label>{t('Dạng bài','Exercise type')}<select value={kind} onChange={e=>setKind(e.target.value)} disabled={busy}>
        {Object.entries(modes).map(([k,v])=><option key={k} value={k}>{t(v.vi,v.en)}</option>)}
      </select></label><label className="studioLevel">{t('Trình độ CEFR','CEFR level')}<select aria-describedby={levelGuide} value={level} onChange={e=>setLevel(e.target.value)} disabled={busy}>{levels.map(x=><option key={x} value={x}>{cefrLabel(x)}</option>)}</select></label></div>
      <IeltsLevelGuide id={levelGuide} />
      {kind==='topic'&&<><div className="studioActions">
        <button type="button" disabled={busy} onClick={()=>setTopic(t('Các loài động vật và cách nói về chúng','Animals and how to talk about them'))}>{t('Các loài động vật','Animals')}</button>
        <button type="button" disabled={busy} onClick={()=>setTopic(t('Thành ngữ tiếng Anh thường dùng hằng ngày','Common everyday English idioms'))}>{t('Thành ngữ','Idioms')}</button>
      </div><label>{t('Số mục (1–50)','Number of items (1–50)')}
        <input type="number" min="1" max={topicLimit} step="1" required value={count} onChange={e=>setCount(e.target.value===''?'':Number(e.target.value))} disabled={busy}/>
      </label>
      <small>{t('Mỗi mục có đúng một câu ví dụ. Danh sách dài được tạo từng nhóm tối đa 10 mục.','Each item has one example sentence. Longer lists are generated in batches of up to 10.')}</small>
      {busy&&<p role="status">{t('Đã tạo','Generated')} {done}/{count}</p>}</>}
      <label>{t('Bạn muốn luyện chủ đề nào?','What topic would you like to practise?')}
        <textarea required maxLength={500} value={topic} onChange={e=>setTopic(e.target.value)} disabled={busy} placeholder={t('Ví dụ: xin đổi ca làm với đồng nghiệp','Example: asking a colleague to swap a shift')}/>
      </label>
      <small>{t('Chỉ gửi yêu cầu văn bản khi bạn bấm Tạo bài. Đừng nhập thông tin riêng tư.','The text request is sent only when you select Generate. Do not enter private details.')} {canUseGroqBackup(settings)&&t('Gemini dùng Groq dự phòng nếu cần.','Gemini can use Groq as a backup.')}</small>
      <div className="studioActions">{ready?<button className="primary" type="submit" disabled={busy||!topic.trim()||!validCount}>{busy?t('Đang tạo…','Generating…'):t('Tạo bài','Generate')}</button>
        :<button type="button" onClick={openSettings}>{t('Cài đặt AI để tạo bài','Configure AI to generate')}</button>}
        {busy&&<button type="button" onClick={cancel}>{t('Hủy','Cancel')}</button>}
      </div>
    </form>
    {!persistence&&<p role="status">{t('Trình duyệt hiện không cho lưu dữ liệu. Bạn vẫn có thể luyện và mở lại bài tạm khi cửa sổ này còn mở.','Browser storage is unavailable. You can still practise and reopen temporary exercises while this window is open.')}</p>}
    {error&&<p role="alert">{error}</p>}
    {audioError&&lesson&&<p role="alert">{t('Không phát được âm thanh trên trình duyệt. Kiểm tra giọng đọc tiếng Anh hoặc thử phát lại.','Audio could not play in this browser. Check the English voice or try playback again.')}</p>}
    {notice&&<p role="status">{notice==='saved'?t('Đã lưu trên trình duyệt này.','Saved in this browser.'):notice==='session'?t('Đã lưu tạm trong cửa sổ này.','Saved temporarily in this window.'):t('Đã xóa bài.','Exercise deleted.')}</p>}
    {lesson&&<section className="studioPreview"><h3 ref={heading} tabIndex={-1} lang={lang}>{t(lesson.titleVi,lesson.title)}</h3>
      <p>{cefrLabel(lesson.level)} · {t(modes[lesson.kind].vi,modes[lesson.kind].en)}</p>
      <div key={version}>{Render?<Render kind={lesson.kind} exercise={lesson.payload} {...{lang,off,playing}} listen={studioListen}/>:lesson.kind==='topic'?<TopicPractice {...{lesson,lang,playing,off}} listen={studioListen}/>:<TextPractice {...{lesson,lang,playing}} listen={studioListen}/>}</div>
      <div className="studioActions">{!lesson.id&&<button type="button" onClick={store}>{persistence?t('Lưu bài','Save exercise'):t('Lưu tạm','Save temporarily')}</button>}
      <button type="button" onClick={()=>{off();setLesson(null)}}>{t('Đóng bài','Close exercise')}</button></div>
    </section>}
    <section><h3>{t('Bài của tôi','My exercises')}</h3>{!library.length?<p>{t('Chưa có bài đã lưu.','No saved exercises yet.')}</p>
      :<ul className="studioList">{library.map(item=><li key={item.id}><div><strong lang={lang}>{t(item.titleVi,item.title)}</strong> · {cefrLabel(item.level)}</div>
        <div className="studioActions"><button type="button" onClick={()=>show(item)}>{t('Mở bài','Open exercise')}</button>
        <button type="button" aria-label={t('Xóa '+item.titleVi,'Delete '+item.title)} onClick={()=>remove(item.id)}>{t('Xóa','Delete')}</button></div></li>)}</ul>}
    </section>
  </div>
}
