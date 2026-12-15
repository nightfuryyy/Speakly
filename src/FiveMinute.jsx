import { useUiText } from './UiLanguage.jsx'
import { Select, SpeedSelect } from './Select.jsx'
import React, { useState, useMemo, useEffect } from 'react'
import { ArrowLeft, ArrowRight, CalendarCheck, Check, Pause, Play } from 'lucide-react'
import { migrateRoutine, readRoutine, routineDay, routinePrompts, routineTomorrow, writeRoutine } from './fiveMinuteStore'
import './fiveMinute.css'
import { useContent } from './Curriculum'

const steps = ['Nghe mẫu', 'Ghi âm và sửa', 'Tự trả lời', 'Hẹn ôn lại']
const instructions = [
  'Nghe cách người nói ngắt câu và nhấn từ. Bạn có thể giảm tốc độ để nghe rõ hơn.',
  'Ghi âm riêng câu dưới đây. Nghe bản ghi, chọn một chỗ cần sửa rồi thử nói lại.',
  'Trả lời câu hỏi bằng một câu tiếng Anh mới về trải nghiệm của bạn.',
  'Lần ôn tới, hãy thử nói lại câu của mình trước khi nghe mẫu.',
]

export function FiveMinute({
  items, Practice, settings, listen, off, playing, rate, setRate, open, onRecord, offerPack,
  onHome, onReview, onBrowse, sentencesDue,
}) {
  const ui = useUiText()
  const { situation: situations } = useContent()
  const prompts = useMemo(() => routinePrompts(items, situations), [items, situations])
  const [saved, setState] = useState(() => {
    const previous = readRoutine()
    // Show a completion summary for this visit, not on the next launch.
    return previous.active?.step === 4 ? { ...previous, active: null } : previous
  })
  const [heard, setHeard] = useState(false)
  const [temporary, setTemporary] = useState(false)
  const state = useMemo(() => migrateRoutine(saved, prompts), [saved, prompts])
  useEffect(() => {
    if (state === saved) return
    setState(state)
    setTemporary(!writeRoutine(state))
  }, [state, saved])
  const today = routineDay()
  const { active, reviews, intervals, paused = [] } = state
  const due = prompts
    .filter(({ id }) => reviews[id] && reviews[id] <= today)
    .sort((a, b) => reviews[a.id].localeCompare(reviews[b.id]))
  const resumed = active && prompts.find(({ id }) => id === active.id &&
    (active.step < 4 || (reviews[id] > today && !due.length)))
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
          {ui("Tiếp tục bài đang dở ·")} {prompts.find(p => p.id === other.id).title} {ui("· Bước")} {other.step + 1}
        </button>}
        <label>{ui("Chọn tình huống khác")}
          <Select className="scenePicker" aria-label={ui("Chọn bài luyện 5 phút")} disabled={blocked}
            value={item?.goal ? item.id : ''} onChange={e => switchLesson(e.target.value)}>
            {regular && <option value="">{!item?.goal ? ui("Bài hiện tại trong kho") : ui("Bài tiếp theo trong kho")}</option>}
            {others.filter(entry => !situations.some(s => s.id === entry.id)).map(entry =>
              <option key={entry.id} value={entry.id}>{ui("Tiếp tục ·")} {prompts.find(p => p.id === entry.id).title}</option>)}
            {choices.map(s => <option value={s.id} key={s.id}>{s.level} · {ui(s.title)}
              {others.some(entry => entry.id === s.id) ? ' ' + ui("· Đang dở") : ''}</option>)}
          </Select>
        </label>
        {hasDraft && <small>{ui("Đổi bài sẽ giữ bước học, nhưng không giữ bản thu hay câu trả lời nháp.")}</small>}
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
            {playing === 'five-minute-sample' ? ui("Dừng phát") : ui("Nghe mẫu")}
          </button>
          <SpeedSelect label={ui("Tốc độ đọc")} {...{ rate, setRate, off }} disabled={blocked} />
        </div>
        {voice !== 'device' && (
          <small>{ui('{provider} nhận văn bản khi bấm nghe.', { provider: voice === 'gemini' ? 'Gemini' : 'Groq' })}</small>
        )}
      </>
    )
  }

  function nextButton(label, disabled = false, values) {
    return <button className="primary" disabled={disabled} onClick={() => advance()}>
      {ui(label, values)} <ArrowRight size={17} />
    </button>
  }

  const completed = !item || step === 4
  return (
    <div className="card fiveMinute"
      data-guide-key={[prompts.indexOf(item), !!items[0]?.legacyId, hints, heard].join(':')}
      data-guide-step={completed ? 'complete' : recall ? 'recall' : ['listen', 'record', 'respond', 'schedule'][step]}>
      <div className="fiveMinuteHeader">
        <button type="button" onClick={onHome}><ArrowLeft />{ui("Luyện nói")}</button>
        <h1>{ui("Buổi 5 phút")}</h1>
        <span aria-live="polite">{completed ? ui("Đã xong") : ui("Bước {step}/4", { step: step + 1 })}</span>
      </div>
      <section aria-label={ui("Buổi luyện nói 5 phút")}>
      {temporary && <p role="status">{ui("Chỉ lưu trong phiên này. Trình duyệt không lưu được lịch ôn.")}</p>}
      {(completed || step === 0 || step === 3) && offerPack?.()}
      {completed ? (
        <div className="fiveMinuteBody">
          <CalendarCheck className="fiveMinuteCalendar" aria-hidden="true" />
          <h2>{item ? ui("Đã hoàn thành buổi luyện") : ui("Bạn đã ôn hết bài đến hạn")}</h2>
          <p>{item ? ui('Ngày ôn câu này · {date}', { date: reviews[item.id]?.split('-').reverse().join('/') || '' }) : ui("Hãy quay lại khi đến ngày ôn bài tiếp theo.")}</p>
          {remaining.length > 0 && picker()}
          <div className="routineActions">
            <button className="primary" data-primary="true" onClick={onHome}>
              <ArrowLeft /> {ui("Về Luyện nói")}
            </button>
            {sentencesDue > 0 && (
              <button className="bordered" onClick={onReview}>
                {ui("Ôn {count} câu đến hạn", { count: sentencesDue })}
              </button>
            )}
            <button className="bordered" onClick={next ? () => save({ ...state, active: null }) : onBrowse}>
              {ui("Luyện bài khác")} <ArrowRight size={17} />
            </button>
          </div>
        </div>
      ) : (
        <>
          <ol className="fiveMinuteSteps" aria-label={ui("Tiến độ buổi luyện")}>
            {steps.map((label, i) => (
              <li key={label} aria-current={i === step ? 'step' : undefined} data-done={i < step}>
                <span>{i < step ? <Check size={16} aria-label={ui("Đã xong")} /> : i + 1}</span>
                {ui(i === 0 && recall ? "Thử nhớ lại" : label)}
              </li>
            ))}
          </ol>
          <div className="fiveMinuteBody">
            {(step === 0 || step === 3) && picker()}
            <p className="fiveMinuteLesson">
              {reviews[item.id] ? ui("Bài ôn") : ui("Bài mới")}
              {!recall && <> · {ui(step === 2 ? item.category || 'Công việc' : item.title)}</>}
            </p>
            <h2 aria-live="polite">{ui(recall ? "Thử nhớ lại" : steps[step])}</h2>
            <p>{recall
              ? ui('Thử nói lại câu trả lời của bạn bằng tiếng Anh. Nếu chưa nhớ, hãy mở bài mẫu để luyện lại.')
              : item.goal && step === 2 ? ui('Nghe câu trả lời của người đối thoại rồi tự ứng biến.')
              : ui(instructions[step])}</p>
            {recall && (
              <>
                <p className="studyLine" lang="en">{item.recall || item.question}</p>
                <button className="primary" onClick={() =>
                  save({ ...state, active: { id: item.id, step: 0, revealedFor: dueDate } })
                }>
                  {ui("Xem bài mẫu")} <ArrowRight size={17} aria-hidden="true" />
                </button>
              </>
            )}
            {step === 0 && !recall && (
              <>
                {sample(false)}
                {nextButton('Sang bước ghi âm', !heard)}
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
                    {offerPack?.(blocked)}
                    {picker(blocked, !!clip || !!text)}
                    {step === 1 ? (
                      <>
                        {sample(blocked)}
                        <p className="fiveMinuteTip">
                          {item.phrase?.trim() && item.line.toLowerCase().includes(item.phrase.trim().toLowerCase())
                            ? ui(item.tip)
                            : ui('Chọn một cụm ngắn ngay trong câu này. Nghe mẫu, đọc lại cụm đó, rồi thử cả câu.')}
                        </p>
                        {clip && (
                          <button className="compareAB" disabled={blocked} onClick={() =>
                            listen('five-minute-compare', sampleText, audio, rate, false, {
                              voice,
                              after: clip.url,
                            })
                          }>
                            {ui("Nghe mẫu rồi nghe lại")}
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
                              {playing === 'scene' ? <Pause/> : <Play/>} {ui("Nghe câu hỏi")}
                            </button>
                            {hints < 3 && <button className="bordered" disabled={blocked}
                              onClick={() => save({...state, active:{...current, hints:hints+1}})}>
                              {ui(['Gợi ý bằng tiếng Việt', 'Gợi ý mở đầu', 'Xem câu trả lời mẫu'][hints])}
                            </button>}
                          </div>
                          {hints > 0 && <p className="fiveMinuteTip" aria-live="polite">
                            {item.goal} {hints > 1 && <span lang="en">{hints === 2 ? item.starter + '…' : item.answer}</span>}
                          </p>}
                        </>}
                      </>
                    )}
                    {practice}
                    {nextButton(step === 1 ? 'Xong bước này' : clip ? 'Đã trả lời xong' : 'Hoàn thành trả lời', blocked || !(clip || (step === 2 && text.trim())))}
                  </>
                )}
              </Practice>
            )}
            {step === 3 && <>
              {item.goal && <p className="fiveMinuteTip">{ui("Tự đối chiếu ·")} {item.goal}</p>}
              {hints > 0 && <p>{ui("Bạn đã dùng gợi ý. Ngày mai hãy thử lại mà không mở gợi ý.")}</p>}
              {nextButton(delay === 1 ? 'Hẹn ôn ngày mai' : 'Hẹn ôn sau {count} ngày', false, { count: delay })}
              {delay > 1 && <button className="bordered" onClick={() => advance(1)}>{ui("Chưa nhớ, ôn ngày mai")}</button>}
            </>}
          </div>
        </>
      )}
      </section>
    </div>
  )
}
