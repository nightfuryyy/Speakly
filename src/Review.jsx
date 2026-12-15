import { saveProgressGroup } from './progress.js'
import { useUiText } from './UiLanguage.jsx'
import React, { useEffect, useRef, useState } from 'react'
import {
  ArrowUpRight,
  Bookmark,
  BookmarkMinus,
  CircleCheck,
  Clock3,
  Eye,
  Lightbulb,
  Pause,
  RotateCcw,
  Volume2,
} from 'lucide-react'
import { useContent } from './Curriculum'
import { sentence as validSentence } from './backup'
import { topicAudio } from './topicAudio'
import './review.css'

const storageKey = 'speakly-review'
const minute = 60_000
const day = 1_440 * minute
const dateFormat = new Intl.DateTimeFormat('vi-VN', {
  dateStyle: 'medium',
  timeStyle: 'short',
})
function loadSchedule() {
  try {
    const value = JSON.parse(localStorage.getItem(storageKey))
    return Object.fromEntries(
      Object.entries(value ?? {}).filter(
        ([id, entry]) =>
          validSentence(id) &&
          Number.isFinite(entry?.dueAt) &&
          entry.dueAt >= 0 &&
          entry.dueAt <= 8.64e15 &&
          Number.isInteger(entry.days) &&
          entry.days >= 0 &&
          entry.days <= 180,
      ),
    )
  } catch {
    return {}
  }
}

function dueSentenceIds(ids, schedule, now) {
  return ids.filter((id) => (schedule[id]?.dueAt ?? 0) <= now)
}

export function reviewDueCount(saved, schedule, now) {
  return dueSentenceIds([...new Set(saved)], schedule, now).length
}

function choices(previousDays) {
  const medium = Math.min(180, Math.max(1, previousDays * 2))
  const easy = Math.min(180, Math.max(3, Math.ceil(previousDays * 2.5)))
  return [
    { label: 'Khó', detail: '10 phút nữa', days: 0, delay: 10 * minute },
    {
      label: 'Vừa',
      detail: medium + ' ngày nữa',
      days: medium,
      delay: medium * day,
    },
    { label: 'Dễ', detail: easy + ' ngày nữa', days: easy, delay: easy * day },
  ]
}

export function useReviewSchedule(active) {
  const [schedule, setSchedule] = useState(loadSchedule)
  const [now, setNow] = useState(Date.now)
  const pending = useRef({})
  useEffect(() => {
    function sync(event) {
      if (!event.key || event.key === storageKey)
        setSchedule({ ...loadSchedule(), ...pending.current })
    }
    window.addEventListener('storage', sync)
    return () => window.removeEventListener('storage', sync)
  }, [])
  useEffect(() => {
    if (!active) return
    const tick = () => setNow(Date.now())
    tick()
    const timer = setInterval(tick, minute)
    document.addEventListener('visibilitychange', tick)
    return () => {
      clearInterval(timer)
      document.removeEventListener('visibilitychange', tick)
    }
  }, [active])
  function gradeSentence(id, days, delay) {
    const at = Date.now()
    const entry = { days, dueAt: at + delay }
    setNow(at)
    pending.current[id] = entry
    function commit() {
      const merged = { ...loadSchedule(), ...pending.current }
      try {
        saveProgressGroup(storageKey, merged)
        pending.current = {}
      } catch {}
      setSchedule(merged)
    }
    if (navigator.locks) return navigator.locks.request(storageKey, commit).catch(commit)
    commit()
  }
  return { schedule, gradeSentence, now }
}

export function Review({ saved, onOpen, onRemove, listen, off, playing, rate, voice, schedule, gradeSentence, now }) {
  const ui = useUiText()
  const { sentences } = useContent()
  const ids = [...new Set(saved)].filter((id) => Object.hasOwn(sentences, id))
  const dueIds = dueSentenceIds(ids, schedule, now)
  const [session, setSession] = useState(() => ({
    queue: dueSentenceIds(ids, schedule, Date.now()),
    completed: 0,
  }))
  const [revealedId, setRevealedId] = useState(null)
  const remaining = session.queue.filter((id) => ids.includes(id))
  const current = sentences[remaining[0]]
  const revealed = current?.id === revealedId
  const playingSample = playing === 'review' || playing === 'loading:review'
  const focusTarget = useRef(null)
  const moveFocus = useRef(false)

  useEffect(() => {
    if (moveFocus.current) {
      focusTarget.current?.focus()
      moveFocus.current = false
    }
  }, [current?.id, revealed, session])

  function stopSample() {
    if (playingSample) off()
  }

  function start(queue) {
    stopSample()
    moveFocus.current = true
    setRevealedId(null)
    setSession({ queue, completed: 0 })
  }

  const [grading, setGrading] = useState(false)
  async function grade({ days, delay }) {
    if (grading) return
    setGrading(true)
    stopSample()
    await gradeSentence(current.id, days, delay)
    setGrading(false)
    moveFocus.current = true
    setRevealedId(null)
    setSession((previous) => ({
      queue: remaining.slice(1),
      completed: previous.completed + 1,
    }))
  }

  function open(id) {
    stopSample()
    onOpen(id)
  }

  function remove(id) {
    if (id === current?.id) {
      stopSample()
      moveFocus.current = true
      setRevealedId(null)
      setSession((previous) => ({
        ...previous,
        queue: previous.queue.filter((item) => item !== id),
      }))
    }
    onRemove(id)
  }

  if (!ids.length) {
    return (
      <section className="sp-review-panel sp-review-empty">
        <span className="sp-review-state-icon">
          <Bookmark size={25} />
        </span>
        <h2 ref={focusTarget} tabIndex={-1}>
          {ui("Chưa có câu nào được lưu")}
        </h2>
        <p>{ui("Nhấn “Lưu câu” trong bài luyện nói để thêm câu vào danh sách ôn tập.")}</p>
      </section>
    )
  }

  return (
    <div className="sp-review" data-guide-key={session.completed}>
      <section className="sp-review-panel sp-review-session" aria-label={ui("Phiên ôn tập")}>
        <div className="sp-review-session-top">
          <h2>{ui("Ôn câu đã lưu")}</h2>
          <span className="sp-review-due" role="status">
            <Clock3 size={16} /> {ui('{count} câu đến hạn', { count: dueIds.length })}
          </span>
        </div>
        {current ? (
          <>
            <div className="sp-review-progress">
              <p>
                {ui("Câu")} {session.completed + 1} / {session.completed + remaining.length}
              </p>
              <progress
                aria-label={ui("Tiến độ ôn tập")}
                value={session.completed}
                max={session.completed + remaining.length}
              />
            </div>
            <div className="sp-review-card">
              <span className="sp-review-topic">{ui(current.topic)}</span>
              <h3 ref={revealed ? null : focusTarget} tabIndex={-1}>
                {current.vietnamese}
              </h3>
              {revealed ? (
                <div className="sp-review-answer">
                  <h3 lang="en" ref={focusTarget} tabIndex={-1}>
                    {current.english}
                  </h3>
                  <p className="sp-review-ipa">/{current.ipa}/</p>
                  {current.tip && (
                    <p className="sp-review-tip">
                      <Lightbulb size={18} />
                      <span>{ui(current.tip)}</span>
                    </p>
                  )}
                </div>
              ) : (
                <p className="sp-review-instruction">
                  {ui("Thử nói câu này bằng tiếng Anh trước khi xem đáp án.")}
                </p>
              )}
            </div>
            <div className="sp-review-actions">
              {revealed ? (
                <button
                  type="button"
                  className="sp-review-button"
                  onClick={() =>
                    playingSample
                      ? off()
                      : listen(
                          'review',
                          current.english,
                          topicAudio(current.id, current.english),
                          rate,
                          false,
                          topicAudio(current.id, current.english) ? {} : { voice },
                        )
                  }
                >
                  {playingSample ? <Pause /> : <Volume2 />}
                  {playingSample ? ui("Dừng phát") : ui("Nghe mẫu")}
                </button>
              ) : (
                <button
                  type="button"
                  className="sp-review-button sp-review-primary"
                  onClick={() => {
                    moveFocus.current = true
                    setRevealedId(current.id)
                  }}
                >
                  <Eye /> {ui("Xem đáp án")}
                </button>
              )}
              <button type="button" className="sp-review-button" onClick={() => open(current.id)}>
                {ui("Mở bài gốc")} <ArrowUpRight />
              </button>
            </div>
            {revealed && (
              <div className="sp-review-grading">
                <p>{ui("Bạn nhớ câu này đến mức nào?")}</p>
                <div className="sp-review-grades">
                  {choices(schedule[current.id]?.days ?? 0).map((choice) => (
                    <button
                      type="button"
                      className="sp-review-button sp-review-grade"
                      disabled={grading}
                      key={choice.label}
                      onClick={() => grade(choice)}
                    >
                      <span>{ui(choice.label)}</span>
                      <small>{choice.days ? ui('{count} ngày nữa', { count: choice.days }) : ui(choice.detail)}</small>
                    </button>
                  ))}
                </div>
              </div>
            )}
          </>
        ) : (
          <div className="sp-review-empty sp-review-complete" data-complete={session.completed > 0}>
            <span className="sp-review-state-icon">
              <CircleCheck size={25} />
            </span>
            <h3 ref={focusTarget} tabIndex={-1}>
              {session.completed ? ui("Hoàn thành phiên ôn tập") : ui("Chưa có câu đến hạn")}
            </h3>
            <p>
              {session.completed
                ? ui('Bạn đã ôn {count} câu. Lịch ôn tiếp theo đã được cập nhật.', { count: session.completed })
                : ui("Bạn có thể ôn trước thời hạn bất cứ lúc nào.")}
            </p>
            <div className="sp-review-actions">
              {dueIds.length > 0 && (
                <button
                  type="button"
                  className="sp-review-button sp-review-primary"
                  onClick={() => start(dueIds)}
                >
                  {ui("Ôn câu đến hạn")}
                </button>
              )}
              <button
                type="button"
                className={dueIds.length ? 'sp-review-button' : 'sp-review-button sp-review-primary'}
                onClick={() => start(ids)}
              >
                <RotateCcw /> {ui("Ôn tất cả")}
              </button>
            </div>
          </div>
        )}
      </section>
      <section className="sp-review-panel sp-review-library" aria-label={ui("Câu đã lưu")}>
        <div className="sp-review-library-top">
          <h2>{ui("Câu đã lưu")}</h2>
          <span>{ui('{count} câu', { count: ids.length })}</span>
        </div>
        <ul className="sp-review-list">
          {ids.map((id) => {
            const sentence = sentences[id]
            const dueAt = schedule[id]?.dueAt ?? 0
            return (
              <li key={id} className="sp-review-item">
                <div>
                  <button type="button" className="sp-review-open" onClick={() => open(id)}>
                    {sentence.vietnamese} <ArrowUpRight size={15} />
                  </button>
                  <p>{ui(sentence.topic)}</p>
                  {dueAt <= now ? (
                    <span className="sp-review-item-due">{ui("Đến hạn")}</span>
                  ) : (
                    <span className="sp-review-date">{ui("Ôn lại")} {dateFormat.format(dueAt)}</span>
                  )}
                </div>
                <button
                  type="button"
                  className="sp-review-remove"
                  aria-label={ui("Bỏ lưu")}
                  title={ui("Bỏ lưu")}
                  onClick={() => remove(id)}
                >
                  <BookmarkMinus />
                </button>
              </li>
            )
          })}
        </ul>
      </section>
    </div>
  )
}
