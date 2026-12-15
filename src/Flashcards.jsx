import { useUiText } from './UiLanguage.jsx'
import React, { useEffect, useLayoutEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react'
import {
  ArrowLeftRight,
  BookOpen,
  Check,
  ChevronRight,
  Clock3,
  Layers3,
  List,
  Pencil,
  Plus,
  RotateCcw,
  Search,
  Sparkles,
  Trash2,
  Volume2,
  X,
} from 'lucide-react'
import { useContent } from './Curriculum'
import { starterExamples } from './studyLessons.js'
import { tomorrowCount } from './reviewDates.js'
import './flashcards.css'

const key = 'speakly-flashcards'
const changeEvent = 'speakly-flashcards-change'
const empty = '{"cards":[],"schedule":{}}'
const minute = 60_000
const day = 1_440 * minute
const dateFormat = new Intl.DateTimeFormat('vi-VN', { dateStyle: 'short', timeStyle: 'short' })
let volatile

function useStarter() {
  const { topic: topics } = useContent()
  return useMemo(() => starterExamples.map(([slot, line, sample]) => {
    const topic = topics[slot]
    const [front, , back] = topic.lines[line]
    const example = topic.examples?.[line] || sample
    return { id: 'starter-' + slot + '-' + line, front, back, example, source: topic.name }
  }), [topics])
}

function asText(value) {
  return typeof value === 'string' ? value.trim() : ''
}

function extract(input) {
  const { front, back, example, source } = input
  return {
    front: asText(front),
    back: asText(back),
    example: asText(example),
    source: asText(source),
  }
}

function getRaw() {
  try {
    return volatile ?? window.localStorage.getItem(key) ?? empty
  } catch {
    return volatile ?? empty
  }
}

function read(raw = getRaw()) {
  try {
    const data = JSON.parse(raw)
    const cards = Array.isArray(data?.cards)
      ? data.cards.filter(
          (card) => typeof card?.id === 'string' && asText(card.front) && asText(card.back),
        )
      : []
    const schedule = Object.fromEntries(
      Object.entries(data?.schedule ?? {}).filter(
        ([, item]) =>
          Number.isFinite(item?.dueAt) &&
          item.dueAt >= 0 &&
          item.dueAt < 8.64e15 &&
          Number.isInteger(item.days) &&
          item.days >= 0 &&
          item.days <= 120,
      ),
    )
    return { cards, schedule }
  } catch {
    return { cards: [], schedule: {} }
  }
}

function cardCounts(list, schedule, now, ui) {
  const fresh = list.filter(card => !schedule[card.id]).length
  const due = list.filter(card => schedule[card.id]?.dueAt <= now).length
  const label = [fresh && ui('{count} thẻ mới', { count: fresh }), due && ui('{count} thẻ đến hạn', { count: due })].filter(Boolean).join(' · ')
  return { fresh, due, label: label || ui('Không có thẻ cần học') }
}

export function useCardCounts(active, now) {
  const ui = useUiText()
  const starter = useStarter()
  const raw = useSyncExternalStore(subscribe, active ? getRaw : () => empty, () => empty)
  const data = useMemo(() => read(raw), [raw])
  return useMemo(() => {
    if (!active) return null
    const cards = [...starter, ...data.cards]
    return {
      ...cardCounts(cards, data.schedule, now, ui),
      // Built-in cards do not count as user activity until actually studied.
      total: data.cards.length + starter.filter(card => data.schedule[card.id]).length,
      tomorrow: tomorrowCount(cards.map(card => card.id), data.schedule, now),
    }
  }, [data, active, now, starter, ui])
}

function write(data) {
  const raw = JSON.stringify(data)
  try {
    window.localStorage.setItem(key, raw)
    volatile = undefined
  } catch {
    volatile = raw
  }
  window.dispatchEvent(new Event(changeEvent))
}

function subscribe(update) {
  function storage(event) {
    if (event.key === key || event.key === null) update()
  }
  window.addEventListener(changeEvent, update)
  window.addEventListener('storage', storage)
  return () => {
    window.removeEventListener(changeEvent, update)
    window.removeEventListener('storage', storage)
  }
}

function comparable(text) {
  return asText(text)
    .toLowerCase()
    .normalize('NFC')
    .replace(/[’‘]/g, "'")
    .replace(/[^\p{L}\p{N}\s]/gu, '')
    .replace(/\s+/g, ' ')
    .trim()
}

function searchText(text) {
  return text.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd')
}

function duplicate(cards, fields, id) {
  return cards.some(
    (card) =>
      card.id !== id &&
      comparable(card.front) === comparable(fields.front) &&
      comparable(card.back) === comparable(fields.back),
  )
}

function cardId() {
  return (
    globalThis.crypto?.randomUUID?.() ?? 'card-' + Date.now() + '-' + Math.random().toString(36).slice(2)
  )
}
function Backup({ onImport }) {
  const ui = useUiText()
  const starter = useStarter()
  const [message, status] = useState('')
  function download() {
    const link = document.createElement('a')
    link.download = 'speakly-flashcards.json'
    link.href = URL.createObjectURL(
      new Blob([JSON.stringify({ format: 'speakly-cards-1', ...read() })], { type: 'application/json' }),
    )
    link.click()
    setTimeout(() => URL.revokeObjectURL(link.href), 3000)
  }
  async function restore(event) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file) return
    try {
      if (file.size > 10_000_000) throw Error()
      const raw = await file.text()
      const doc = JSON.parse(raw)
      if (doc?.format !== 'speakly-cards-1' || !Array.isArray(doc.cards)) throw Error()
      const backup = read(raw),
        data = read()
      if (backup.cards.length !== doc.cards.length) throw Error()
      const fingerprint = (c) => JSON.stringify([comparable(c.front), comparable(c.back)])
      const existing = new Set(data.cards.map(fingerprint))
      let added = 0,
        restored = 0
      function merge(oldID, id) {
        const entry = backup.schedule[oldID]
        if (entry && !data.schedule[id]) {
          data.schedule[id] = { days: entry.days, dueAt: entry.dueAt }
          restored++
        }
      }
      starter.forEach((c) => merge(c.id, c.id))
      for (const card of backup.cards) {
        const fields = extract(card),
          identity = fingerprint(fields)
        if (existing.has(identity)) continue
        existing.add(identity)
        const id = cardId()
        data.cards.push({ ...fields, id })
        merge(card.id, id)
        added++
      }
      write(data)
      status(
        ui('Đã thêm {added} thẻ và khôi phục {restored} lịch ôn.', { added, restored }) +
          (volatile ? ' ' + ui('Bộ nhớ trình duyệt đã đầy, thay đổi chỉ giữ trong phiên này.') : ''),
      )
      onImport()
    } catch {
      status(ui('Hãy chọn tệp sao lưu flashcard Speakly dạng JSON, tối đa 10 MB.'))
    }
  }
  return (
    <details className="fc-backup">
      <summary>{ui("Sao lưu và nhập thẻ")}</summary>
      <p>{ui("Tệp chứa thẻ cá nhân và lịch ôn. Khi nhập, giữ nguyên thẻ và lịch hiện có.")}</p>
      <button className="fc-btn" onClick={download}>
        {ui("Tải bản sao lưu")}
      </button>
      <label className="fc-btn">
        {ui("Nhập bản sao lưu")}
        <input aria-label={ui("Nhập bản sao lưu")} type="file" accept=".json" onChange={restore} />
      </label>
      {message && <p role="status">{message}</p>}
    </details>
  )
}

export function saveFlashcard(input) {
  const fields = extract(input)
  if (!fields.front || !fields.back) return false
  const data = read()
  if (duplicate(data.cards, fields)) return false
  const id = cardId()
  write({ ...data, cards: [...data.cards, { id, ...fields }] })
  return true
}

function replacement(id, fields) {
  const data = read()
  if (!data.cards.some((card) => card.id === id) || duplicate(data.cards, fields, id)) return false
  write({ ...data, cards: data.cards.map((card) => (card.id === id ? { id, ...fields } : card)) })
  return true
}

function removeCard(id) {
  const data = read()
  delete data.schedule[id]
  write({ ...data, cards: data.cards.filter((card) => card.id !== id) })
}

function intervals(days = 0) {
  const good = Math.min(120, Math.max(1, days * 2))
  const easy = Math.min(120, Math.max(3, days * 3))
  return [
    { label: 'Học lại', detail: '10 phút nữa', days: 0, delay: 10 * minute },
    { label: 'Nhớ rồi', detail: good + ' ngày nữa', days: good, delay: good * day },
    { label: 'Rất dễ', detail: easy + ' ngày nữa', days: easy, delay: easy * day },
  ]
}

function CardEditor({ card, onClose, onSave, onDelete }) {
  const ui = useUiText()
  const dialog = useRef(null)
  const [error, setError] = useState('')
  const [confirming, setConfirming] = useState(false)

  useLayoutEffect(() => {
    const el = dialog.current
    const opener = document.activeElement
    el.showModal()
    return () => {
      el.close()
      if (opener?.isConnected) opener.focus({ preventScroll: true })
    }
  }, [])

  function submit(event) {
    event.preventDefault()
    const fields = extract(Object.fromEntries(new FormData(event.currentTarget)))
    if (!fields.front || !fields.back) {
      setError(ui('Nhập nội dung cho cả hai mặt thẻ.'))
      return
    }
    if (!onSave(fields)) setError(ui('Thẻ này đã có trong bộ của bạn.'))
  }

  return (
    <dialog
      className="fc-dialog"
      ref={dialog}
      aria-labelledby="fc-editor-title"
      onCancel={(event) => {
        event.preventDefault()
        onClose()
      }}
    >
      <form className="fc-form" onSubmit={submit}>
        <div className="fc-panel-header">
          <h2 id="fc-editor-title">{card ? ui("Sửa thẻ") : ui("Thêm thẻ mới")}</h2>
          <button type="button" className="fc-icon-btn" aria-label={ui("Đóng")} onClick={onClose}>
            <X />
          </button>
        </div>
        <label>
          {ui("Mặt trước · Tiếng Anh")}
          <input name="front" aria-label={ui("Mặt trước · Tiếng Anh")} defaultValue={card?.front} required maxLength={400} />
        </label>
        <label>
          {ui("Mặt sau · Tiếng Việt")}
          <input name="back" aria-label={ui("Mặt sau · Tiếng Việt")} defaultValue={card?.back} required maxLength={400} />
        </label>
        <label>
          {ui("Ví dụ bằng tiếng Anh")} <span>{ui("(tùy chọn)")}</span>
          <textarea name="example" aria-label={ui("Ví dụ bằng tiếng Anh")} defaultValue={card?.example} rows={2} maxLength={600} />
        </label>
        <label>
          {ui("Nguồn")} <span>{ui("(tùy chọn)")}</span>
          <input name="source" aria-label={ui("Nguồn")} defaultValue={card?.source} maxLength={140} />
        </label>
        {error && (
          <p className="fc-error" role="alert">
            {error}
          </p>
        )}
        {confirming && <p role="status">{ui("Xóa thẻ này cùng lịch ôn của thẻ?")}</p>}
        <div className="fc-dialog-actions">
          {card &&
            (confirming ? (
              <button className="fc-danger" type="button" onClick={onDelete}>
                {ui("Xác nhận xóa")}
              </button>
            ) : (
              <button className="fc-danger" type="button" onClick={() => setConfirming(true)}>
                <Trash2 /> {ui("Xóa thẻ")}
              </button>
            ))}
          <button
            type="button"
            className="fc-btn"
            onClick={confirming ? () => setConfirming(false) : onClose}
          >
            {ui("Hủy")}
          </button>
          {!confirming && (
            <button type="submit" className="fc-btn fc-primary">
              {ui("Lưu thẻ")}
            </button>
          )}
        </div>
      </form>
    </dialog>
  )
}

export function Flashcards({ listen, off, playing, rate }) {
  const ui = useUiText()
  const starter = useStarter()
  const raw = useSyncExternalStore(subscribe, getRaw, () => empty)
  const { cards, schedule } = useMemo(() => read(raw), [raw])
  const [now, setNow] = useState(Date.now)
  const [deck, setDeck] = useState('starter')
  const [view, setView] = useState('study')
  const [mode, setMode] = useState('flip')
  const [reverse, setReverse] = useState(false)
  const [editor, setEditor] = useState(null)
  const [query, setQuery] = useState('')
  const [revealed, setRevealed] = useState(false)
  const [answer, setAnswer] = useState('')
  const [checked, setChecked] = useState(false)
  const [session, setSession] = useState({ all: false, seen: [], graded: 0 })
  const focusTarget = useRef(null)
  const moveFocus = useRef(false)
  const list = deck === 'starter' ? starter : cards
  const available = card => !schedule[card.id] || schedule[card.id].dueAt <= now
  const starterDue = cardCounts(starter, schedule, now, ui)
  const ownDue = cardCounts(cards, schedule, now, ui)
  const counts = deck === 'starter' ? starterDue : ownDue
  const availableCount = counts.fresh + counts.due
  const pending = list.filter((card) => (session.all || available(card)) && !session.seen.includes(card.id))
  const current = pending[0]
  const prompt = reverse ? current?.back : current?.front
  const solution = reverse ? current?.front : current?.back
  const typedMatch = checked && comparable(answer) === comparable(solution)
  const token = current && 'flashcard-' + current.id
  const isPlaying = Boolean(token && playing === token)
  const normalizedQuery = searchText(query.trim())
  const filtered = list.filter((card) =>
    searchText([card.front, card.back, card.example, card.source].join(' ')).includes(normalizedQuery),
  )

  useEffect(() => {
    const refresh = () => setNow(Date.now())
    const timer = setInterval(refresh, minute)
    document.addEventListener('visibilitychange', refresh)
    return () => {
      clearInterval(timer)
      document.removeEventListener('visibilitychange', refresh)
    }
  }, [])

  useEffect(() => {
    if (moveFocus.current) {
      focusTarget.current?.focus()
      moveFocus.current = false
    }
  }, [current?.id, revealed, reverse, session])

  function clearCard() {
    if (playing?.startsWith('flashcard-')) off()
    setRevealed(false)
    setAnswer('')
    setChecked(false)
  }

  function start(all = false) {
    clearCard()
    setNow(Date.now())
    setSession({ all, seen: [], graded: 0 })
  }

  function switchDeck(next) {
    if (deck === next) return
    start()
    setDeck(next)
    setQuery('')
  }

  function advance(grade) {
    const id = current.id
    const reviewedAt = Date.now()
    if (grade) {
      const data = read()
      data.schedule[id] = { dueAt: reviewedAt + grade.delay, days: grade.days }
      write(data)
    }
    clearCard()
    moveFocus.current = true
    setNow(reviewedAt)
    setSession((previous) => ({
      ...previous,
      seen: [...previous.seen, id],
      graded: previous.graded + Number(Boolean(grade)),
    }))
  }

  function reveal() {
    moveFocus.current = true
    setRevealed(true)
  }

  function save(fields) {
    const saved = editor.card ? replacement(editor.card.id, fields) : saveFlashcard(fields)
    if (!saved) return false
    if (!editor.card) {
      switchDeck('own')
      clearCard()
      setView('library')
      setQuery('')
    }
    setEditor(null)
    return true
  }

  return (
    <div className="fc-root" data-guide-key={[deck, view, mode, reverse, session.seen.length].join(':')}>
      <section className="fc-panel fc-main" aria-label={ui("Flashcard")}>
        <div className="fc-view">
          <button type="button" aria-pressed={view === 'study'} onClick={() => setView('study')}>
            <Sparkles size={18} /> {ui("Luyện thẻ")}
          </button>
          <button
            type="button"
            aria-pressed={view === 'library'}
            onClick={() => {
              clearCard()
              setView('library')
            }}
          >
            <List size={18} /> {ui("Danh sách thẻ")}
          </button>
        </div>

        {view === 'library' ? (
          <div className="fc-library">
            <div className="fc-panel-header">
              <h2>{deck === 'starter' ? ui("Giao tiếp cơ bản") : ui("Thẻ của tôi")}</h2>
              <span className="fc-muted">{ui('{count} thẻ', { count: filtered.length })}</span>
            </div>
            <label className="fc-search">
              <Search size={19} />
              <input
                type="search"
                aria-label={ui("Tìm thẻ")}
                placeholder={ui("Tìm từ, nghĩa, ví dụ…")}
                value={query}
                onChange={(event) => setQuery(event.target.value)}
              />
            </label>
            {filtered.length ? (
              <ul className="fc-list">
                {filtered.map((card) => (
                  <li key={card.id}>
                    <div>
                      <h3 lang="en">{card.front}</h3>
                      <p>{card.back}</p>
                      {card.example && (
                        <p className="fc-example" lang="en">
                          {card.example}
                        </p>
                      )}
                      <small>
                        {[
                          card.source,
                          !schedule[card.id] ? ui('Thẻ mới') : available(card) ? ui('Đến hạn') : ui('Ôn lại') + ' ' + dateFormat.format(schedule[card.id].dueAt),
                        ]
                          .filter(Boolean)
                          .join(' · ')}
                      </small>
                    </div>
                    {deck === 'own' && (
                      <button
                        type="button"
                        className="fc-icon-btn"
                        aria-label={ui('Sửa thẻ') + ': ' + card.front}
                        onClick={() => setEditor({ card })}
                      >
                        <Pencil />
                      </button>
                    )}
                  </li>
                ))}
              </ul>
            ) : (
              <p className="fc-library-empty">
                {list.length ? ui("Không tìm thấy thẻ phù hợp.") : ui("Bạn chưa có thẻ nào.")}
              </p>
            )}
          </div>
        ) : (
          <div className="fc-study">
            <div className="fc-toolbar">
              <div className="fc-modes" aria-label={ui("Chế độ luyện")}>
                <button
                  type="button"
                  aria-pressed={mode === 'flip'}
                  onClick={() => {
                    clearCard()
                    setMode('flip')
                  }}
                >
                  {ui("Lật thẻ")}
                </button>
                <button
                  type="button"
                  aria-pressed={mode === 'recall'}
                  onClick={() => {
                    clearCard()
                    setMode('recall')
                  }}
                >
                  {ui("Gõ đáp án")}
                </button>
              </div>
              <button
                type="button"
                className="fc-btn fc-direction"
                aria-label={ui("Đổi chiều thẻ")}
                onClick={() => {
                  clearCard()
                  setReverse(!reverse)
                }}
              >
                <ArrowLeftRight size={17} /> {reverse ? ui("Việt → Anh") : ui("Anh → Việt")}
              </button>
            </div>

            {current ? (
              <>
                <div className="fc-progress">
                  <span>
                    {ui("Thẻ")} {session.seen.length + 1} / {session.seen.length + pending.length}
                  </span>
                  <progress
                    aria-label={ui("Tiến độ luyện thẻ")}
                    value={session.seen.length}
                    max={session.seen.length + pending.length}
                  />
                  <span role="status">
                    <Clock3 size={15} /> {counts.label}
                  </span>
                </div>
                <div className={revealed ? 'fc-card fc-revealed' : 'fc-card'}>
                  <span className="fc-card-label">
                    {revealed
                      ? reverse
                        ? ui("Tiếng Anh")
                        : ui("Tiếng Việt")
                      : reverse
                        ? ui("Tiếng Việt")
                        : ui("Tiếng Anh")}
                  </span>
                  <h3 ref={focusTarget} tabIndex={-1} lang={reverse === revealed ? 'en' : 'vi'}>
                    {revealed ? solution : prompt}
                  </h3>
                  {revealed && <p className="fc-card-original">{prompt}</p>}
                  {revealed && current.example && (
                    <p className="fc-card-example">
                      <span>{ui("Ví dụ")}</span> <span lang="en">{current.example}</span>
                    </p>
                  )}
                  {(!reverse || revealed) && (
                    <button
                      type="button"
                      className="fc-icon-btn fc-audio"
                      aria-label={isPlaying ? ui("Dừng đọc") : ui("Nghe tiếng Anh")}
                      title={isPlaying ? ui("Dừng đọc") : ui("Nghe tiếng Anh")}
                      onClick={() => (isPlaying ? off() : listen(token, current.front, null, rate))}
                    >
                      {isPlaying ? <X /> : <Volume2 />}
                    </button>
                  )}
                </div>

                {mode === 'recall' && !revealed && (
                  <form
                    className="fc-recall"
                    onSubmit={(event) => {
                      event.preventDefault()
                      if (answer.trim()) {
                        setChecked(true)
                        reveal()
                      }
                    }}
                  >
                    <label htmlFor="fc-recall">{ui(reverse ? 'Gõ đáp án bằng tiếng Anh' : 'Gõ đáp án bằng tiếng Việt')}</label>
                    <div>
                      <input
                        id="fc-recall"
                        value={answer}
                        autoComplete="off"
                        spellCheck={false}
                        onChange={(event) => setAnswer(event.target.value)}
                      />
                      <button type="submit" className="fc-btn fc-primary" disabled={!answer.trim()}>
                        {ui("Kiểm tra")}
                      </button>
                    </div>
                  </form>
                )}
                {checked && (
                  <p
                    className={typedMatch ? 'fc-recall-result fc-correct' : 'fc-recall-result'}
                    role="status"
                  >
                    {typedMatch ? (
                      <>
                        <Check size={18} /> {ui("Khớp với đáp án mẫu.")}
                      </>
                    ) : (
                      <>
                        <span>
                          {ui("Bạn đã nhập")} <strong>“{answer.trim()}”</strong>
                        </span>
                        <span>{ui("So sánh với đáp án mẫu rồi tự chấm.")}</span>
                      </>
                    )}
                  </p>
                )}
                <div className="fc-study-actions">
                  {mode === 'flip' && (
                    <button
                      type="button"
                      className="fc-btn fc-primary"
                      onClick={() => (revealed ? setRevealed(false) : reveal())}
                    >
                      <RotateCcw /> {revealed ? ui("Lật về mặt trước") : ui("Lật xem đáp án")}
                    </button>
                  )}
                  {mode === 'recall' && !revealed && (
                    <button type="button" className="fc-btn" onClick={reveal}>
                      {ui("Xem đáp án")}
                    </button>
                  )}
                  <button type="button" className="fc-btn" onClick={() => advance()}>
                    {ui("Bỏ qua")} <ChevronRight />
                  </button>
                </div>
                {revealed && (
                  <div className="fc-grade">
                    <p>{ui("Mức độ ghi nhớ của bạn")}</p>
                    <div className="fc-grade-options">
                      {intervals(schedule[current.id]?.days).map((grade) => (
                        <button
                          className="fc-btn"
                          type="button"
                          key={ui(grade.label)}
                          onClick={() => advance(grade)}
                        >
                          {ui(grade.label)}
                          <small>{grade.days ? ui('{count} ngày nữa', { count: grade.days }) : ui(grade.detail)}</small>
                        </button>
                      ))}
                    </div>
                  </div>
                )}
              </>
            ) : (
              <div className="fc-empty" data-complete={session.seen.length > 0}>
                <span className="fc-deck-icon">
                  <Layers3 size={24} />
                </span>
                <h3 ref={focusTarget} tabIndex={-1}>
                  {!list.length
                    ? ui("Bạn chưa có thẻ nào")
                    : session.seen.length
                      ? ui("Đã hoàn thành lượt luyện")
                      : ui("Không có thẻ đến hạn")}
                </h3>
                <p>
                  {!list.length
                    ? ui('Thêm từ hoặc cụm từ bạn muốn ghi nhớ.')
                    : session.seen.length
                      ? ui('Bạn đã cập nhật lịch ôn cho {count} thẻ.', { count: session.graded })
                      : ui('Bạn có thể ôn trước thời hạn.')}
                </p>
                <div className="fc-study-actions">
                  {!list.length ? (
                    <button className="fc-btn fc-primary" type="button" onClick={() => setEditor({})}>
                      <Plus /> {ui("Thêm thẻ đầu tiên")}
                    </button>
                  ) : (
                    <>
                      {availableCount > 0 && (
                        <button className="fc-btn fc-primary" type="button" onClick={() => start()}>
                          {counts.fresh ? ui("Học tiếp") : ui("Ôn thẻ đến hạn")}
                        </button>
                      )}
                      <button
                        className={'fc-btn' + (availableCount ? '' : ' fc-primary')}
                        type="button"
                        onClick={() => start(true)}
                      >
                        <RotateCcw /> {ui("Ôn tất cả")}
                      </button>
                    </>
                  )}
                </div>
              </div>
            )}
          </div>
        )}
      </section>
      <aside className="fc-sidebar" aria-label={ui("Bộ flashcard")}>
        <div className="fc-panel fc-decks">
          <div className="fc-panel-header">
            <h2>{ui("Bộ thẻ")}</h2>
            <Layers3 size={20} />
          </div>
          {[
            {
              id: 'starter',
              label: 'Giao tiếp cơ bản',
              icon: BookOpen,
              total: starter.length,
              due: starterDue,
            },
            { id: 'own', label: 'Thẻ của tôi', icon: Layers3, total: cards.length, due: ownDue },
          ].map(({ id, label, icon: Icon, total, due: count }) => (
            <button
              type="button"
              className="fc-deck"
              aria-pressed={deck === id}
              key={id}
              onClick={() => switchDeck(id)}
            >
              <span className="fc-deck-icon">
                <Icon size={19} />
              </span>
              <span>
                <strong>{ui(label)}</strong>
                <small>
                  {total ? (count.fresh === total ? count.label : ui('{count} thẻ', { count: total }) + ' · ' + count.label) : ui('{count} thẻ', { count: 0 })}
                </small>
              </span>
              <ChevronRight size={16} className="fc-deck-arrow" />
            </button>
          ))}
          <button type="button" className="fc-btn fc-primary fc-add" onClick={() => setEditor({})}>
            <Plus /> {ui("Thêm thẻ")}
          </button>
          <Backup
            onImport={() => {
              start()
              setDeck('own')
              setView('library')
              setQuery('')
            }}
          />
        </div>
      </aside>
      {editor && (
        <CardEditor
          card={editor.card}
          onClose={() => setEditor(null)}
          onSave={save}
          onDelete={() => {
            removeCard(editor.card.id)
            setEditor(null)
          }}
        />
      )}
    </div>
  )
}
