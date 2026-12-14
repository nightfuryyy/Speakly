import React, { useState, useMemo } from 'react'
import { ArrowRight, CalendarCheck, Check, Clock, Pause, Play } from 'lucide-react'
import { readRoutine, routineDay, routineTomorrow, writeRoutine } from './fiveMinuteStore'
import './fiveMinute.css'
import { situations } from './situations'
import { splitReadingText } from './passages'

const steps = ['Nghe mẫu', 'Ghi âm và sửa', 'Nói câu mới', 'Hẹn ôn lại']
const instructions = [
  'Nghe cách người nói ngắt câu và nhấn từ. Bạn có thể giảm tốc độ để nghe rõ hơn.',
  'Ghi âm riêng câu dưới đây. Nghe bản ghi, chọn một chỗ cần sửa rồi thử nói lại.',
  'Trả lời câu hỏi bằng một câu tiếng Anh mới về trải nghiệm của bạn.',
  'Lần ôn tới, hãy thử nói lại câu của mình trước khi nghe mẫu.',
]

export function FiveMinute({ items, Practice, settings, listen, off, playing, rate, setRate, open, onRecord }) {
  const prompts = useMemo(()=>items.flatMap((lesson, order)=>{
    const lines = splitReadingText(lesson.text)
    const focus = lines.findIndex(line=>line.toLowerCase().includes(lesson.phrase.toLowerCase()))
    return lines.map((line,i)=>({...lesson,id:lesson.id+'#'+i, line, order:order+items.length*((i-(focus<0?0:focus)+lines.length)%lines.length)}))
  }).sort((a,b)=>a.order-b.order).concat(situations),[items])
  const [state, setState] = useState(readRoutine)
  const [heard, setHeard] = useState(false)
  const [temporary, setTemporary] = useState(false)
  const today = routineDay()
  const { active, reviews, intervals, paused = [] } = state
  const resumed = active && prompts.find(({ id }) => id === active.id &&
    (active.step < 4 || (reviews[id] > today && !Object.values(reviews).some(day=>day<=today))))
  const due = prompts
    .filter(({ id }) => reviews[id] && reviews[id] <= today)
    .sort((a, b) => reviews[a.id].localeCompare(reviews[b.id]))
  const remaining = paused.filter(entry => prompts.some(p => p.id === entry.id))
  const next = due[0] || prompts.find(p => p.id === remaining[0]?.id) || prompts.find(({ id }) => !reviews[id])
  const item = resumed || next
  const current = resumed ? active : remaining.find(entry => entry.id === item?.id)
  const step = current?.step ?? 0
  const dueDate = reviews[item?.id]
  const recall = step === 0 && dueDate <= today && current?.revealedFor !== dueDate
  const hints = [1,2,3].includes(current?.hints) ? current.hints : 0
  const whole = step===0 || item?.text===item?.line
  const sampleText = whole ? item?.text : item?.line
  const audio = whole ? item?.audio : null
  const voice = audio || item?.goal ? 'device' : settings.voice || 'device'

  function save(newState) {
    if (newState.active && newState.paused)
      newState.paused = newState.paused.filter(entry => entry.id !== newState.active.id)
    setState(newState)
    setTemporary(!writeRoutine(newState))
  }

  const delay = hints ? 1 : Math.min(30, (intervals[item?.id] || 0)*2 + 1)
  function advance(days = delay) {
    off()
    setHeard(false)
    const active = { id: item.id, step: step + 1, hints }
    if (step !== 3) return save({ ...state, active })
    save({ ...state, active, reviews:{...reviews,[item.id]:routineTomorrow(days)}, intervals:{...intervals,[item.id]:days} })
  }

  function switchLesson(id) {
    off()
    const pending = paused.filter(entry => entry.id !== item?.id)
    if (current && step < 4 && (step || heard || current.revealedFor)) pending.unshift({ ...current, heard })
    const target = prompts.find(p => p.id === id) || prompts.find(p => !p.goal && !reviews[p.id] && !pending.some(entry => entry.id === p.id))
    if (!target) return
    const active = pending.find(entry => entry.id === target?.id) || { id: target.id, step: 0 }
    setHeard(!!active.heard)
    save({ ...state, paused: pending, active })
  }

  function picker(blocked = false, hasDraft = false) {
    const others = remaining.filter(entry => entry.id !== item?.id)
    const other = others[0]
    const choices = situations.filter(s => !reviews[s.id] || reviews[s.id] <= today || s.id === item?.id)
    const regular = !item?.goal ? item : prompts.find(p => !p.goal && !reviews[p.id] && !others.some(entry => entry.id === p.id))
    if (choices.length + Number(!!regular) < 2 && !other) return null
    return (
      <div className="routineChoices">
        {other && <button className="bordered" disabled={blocked} onClick={() => switchLesson(other.id)}>
          Tiếp tục bài đang dở · {prompts.find(p => p.id === other.id).title} · Bước {other.step + 1}
        </button>}
        <label>Chọn tình huống khác
          <select className="scenePicker" aria-label="Chọn bài luyện 5 phút" disabled={blocked}
            value={item?.goal ? item.id : ''} onChange={e => switchLesson(e.target.value)}>
            {regular && <option value="">{!item?.goal ? 'Bài hiện tại trong kho' : 'Bài tiếp theo trong kho'}</option>}
            {others.filter(entry => !situations.some(s => s.id === entry.id)).map(entry =>
              <option key={entry.id} value={entry.id}>Tiếp tục · {prompts.find(p => p.id === entry.id).title}</option>)}
            {choices.map(s => <option value={s.id} key={s.id}>{s.level} · {s.title}
              {others.some(entry => entry.id === s.id) ? ' · Đang dở' : ''}</option>)}
          </select>
        </label>
        {hasDraft && <small>Đổi bài sẽ giữ bước học, nhưng không giữ bản thu hay câu trả lời nháp.</small>}
      </div>
    )
  }

  function sample(blocked) {
    return (
      <>
        <p className="studyLine" lang="en">{sampleText}</p>
        <div className="tools">
          <button className="sample" disabled={blocked} onClick={() => {
            if (step === 0 && !resumed) save({ ...state, active: { id: item.id, step } })
            setHeard(true)
            listen('five-minute-sample', sampleText, audio, rate, false, { voice })
          }}>
            {playing === 'five-minute-sample' ? <Pause /> : <Play />}
            {playing === 'five-minute-sample' ? 'Dừng phát' : 'Nghe mẫu'}
          </button>
          <select className="readSpeed" aria-label="Tốc độ đọc" value={rate}
            disabled={blocked} onChange={(e) => {
              off()
              setRate(+e.target.value)
            }}>
            {[0.5, 0.75, 1, 1.25].map((speed) => <option key={speed} value={speed}>{speed}x</option>)}
          </select>
        </div>
        {voice !== 'device' && (
          <small>Giọng đọc {voice === 'gemini' ? 'Gemini' : 'Groq'} nhận văn bản khi bấm nghe.</small>
        )}
      </>
    )
  }

  function nextButton(label, disabled = false) {
    return <button className="primary" disabled={disabled} onClick={() => advance()}>
      {label} <ArrowRight size={17} />
    </button>
  }

  const completed = !item || step === 4
  return (
    <section className="card fiveMinute" aria-label="Buổi luyện nói 5 phút">
      <div className="fiveMinuteHeader">
        <Clock size={19} aria-hidden="true" />
        <span>Buổi luyện nói 5 phút</span>
      </div>
      {temporary && <p role="status">Chỉ lưu trong phiên này. Trình duyệt không lưu được lịch ôn.</p>}
      {completed ? (
        <div className="fiveMinuteBody">
          <CalendarCheck className="fiveMinuteCalendar" aria-hidden="true" />
          <h2>{item ? 'Đã hoàn thành buổi luyện' : 'Bạn đã ôn hết bài đến hạn'}</h2>
          <p>{item ? 'Ngày ôn câu này · ' + reviews[item.id]?.split('-').reverse().join('/') : 'Hãy quay lại khi đến ngày ôn bài tiếp theo.'}</p>
          {remaining.length > 0 && picker()}
          {item && next && (
            <button className="bordered" onClick={() => save({ ...state, active: null })}>
              Luyện bài khác <ArrowRight size={17} />
            </button>
          )}
        </div>
      ) : (
        <>
          <ol className="fiveMinuteSteps" aria-label="Tiến độ buổi luyện">
            {steps.map((label, i) => (
              <li key={label} aria-current={i === step ? 'step' : undefined} data-done={i < step}>
                <span>{i < step ? <Check size={16} aria-label="Đã xong" /> : i + 1}</span>
                {i === 0 && recall ? 'Tự nhớ lại' : label}
              </li>
            ))}
          </ol>
          <div className="fiveMinuteBody">
            {(step === 0 || step === 3) && picker()}
            <p className="fiveMinuteLesson">
              {reviews[item.id] ? 'Bài ôn' : 'Bài mới'}
              {!recall && <> · {step===2 ? item.category : item.title}</>}
            </p>
            <h2 aria-live="polite">{recall ? 'Tự nhớ lại' : steps[step]}</h2>
            <p>{recall
              ? 'Thử nói lại câu trả lời của bạn bằng tiếng Anh. Nếu chưa nhớ, hãy mở bài mẫu để luyện lại.'
              : item.goal && step === 2 ? 'Nghe câu trả lời của người đối thoại rồi tự ứng biến.'
              : instructions[step]}</p>
            {recall && (
              <>
                <p className="studyLine" lang="en">{item.recall || item.question}</p>
                <button className="primary" onClick={() =>
                  save({ ...state, active: { id: item.id, step: 0, revealedFor: dueDate } })
                }>
                  Xem bài mẫu <ArrowRight size={17} aria-hidden="true" />
                </button>
              </>
            )}
            {step === 0 && !recall && (
              <>
                {sample(false)}
                {nextButton('Tiếp tục ghi âm', !heard)}
              </>
            )}
            {(step === 1 || step === 2) && (
              <Practice
                key={item.id + '-' + step}
                reading
                chat={step === 2}
                sample={step === 1 ? item.line : undefined}
                en={step === 2 ? item.question : undefined}
                topic={{
                  level: item.level || 'B1',
                  role: item.role || 'a friendly speaking tutor',
                  goal: step === 2 && item.goal ? item.goal : 'Give me one concrete speaking improvement.',
                }}
                {...{ settings, listen, off, playing, rate, open, onRecord, voice }}
              >
                {({ practice, blocked, clip, text }) => (
                  <>
                    {picker(blocked, !!clip || !!text)}
                    {step === 1 ? (
                      <>
                        {sample(blocked)}
                        <p className="fiveMinuteTip">
                          {item.phrase?.trim() && item.line.toLowerCase().includes(item.phrase.trim().toLowerCase())
                            ? item.tip
                            : 'Chọn một cụm ngắn ngay trong câu này. Nghe mẫu, đọc lại cụm đó, rồi thử cả câu.'}
                        </p>
                        {clip && (
                          <button className="compareAB" disabled={blocked} onClick={() =>
                            listen('five-minute-compare', sampleText, audio, rate, false, {
                              voice,
                              after: clip.url,
                            })
                          }>
                            Nghe mẫu rồi nghe mình
                          </button>
                        )}
                      </>
                    ) : (
                      <>
                        <p className="studyLine" lang="en">{item.question}</p>
                        {item.goal && <>
                          <div className="tools">
                            <button className="sample" disabled={blocked}
                              onClick={() => listen('scene', item.question, null, rate)}>
                              {playing === 'scene' ? <Pause/> : <Play/>} Nghe câu hỏi
                            </button>
                            {hints < 3 && <button className="bordered" disabled={blocked}
                              onClick={() => save({...state, active:{...current, hints:hints+1}})}>
                              {['Gợi ý bằng tiếng Việt', 'Gợi ý mở đầu', 'Xem câu trả lời mẫu'][hints]}
                            </button>}
                          </div>
                          {hints > 0 && <p className="fiveMinuteTip" aria-live="polite">
                            {item.goal} {hints > 1 && <span lang="en">{hints === 2 ? item.starter + '…' : item.answer}</span>}
                          </p>}
                        </>}
                      </>
                    )}
                    {practice}
                    {nextButton(step === 1 ? 'Đã sửa một điểm' : clip ? 'Đã nói câu mới' : 'Hoàn thành câu mới', blocked || !(clip || (step === 2 && text.trim())))}
                  </>
                )}
              </Practice>
            )}
            {step === 3 && <>
              {item.goal && <p className="fiveMinuteTip">Tự đối chiếu · {item.goal}</p>}
              {hints > 0 && <p>Bạn đã dùng gợi ý. Ngày mai hãy thử lại mà không mở gợi ý.</p>}
              {nextButton(delay===1?'Hẹn ôn ngày mai':'Hẹn ôn sau '+delay+' ngày')}
              {delay > 1 && <button className="bordered" onClick={() => advance(1)}>Chưa nhớ, ôn ngày mai</button>}
            </>}
          </div>
        </>
      )}
    </section>
  )
}
