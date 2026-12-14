import { useUiText } from './UiLanguage.jsx'
import React, { useState } from 'react'
import {
  CheckCircle2,
  Headphones,
  Search,
  Shuffle,
  AudioLines,
  BookOpen,
  Mic,
  Volume2,
} from 'lucide-react'
import { scoreListening } from './dictation.js'
import { MissedCards } from './CardButton'
import './speakingLibrary.css'
const fold = (s) => s.trim().toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd')
export function SpeakingLibrary({ items, done, select, filters, setFilters, loading }) {
  const ui = useUiText()
  const { type, query, unfinished } = filters
  const patch = (p) => setFilters({ ...filters, ...p })
  const categories = [...new Set(items.map((i) => i.category || 'Công việc'))]
  const levels = ['A2', 'B1', 'B2'].filter((l) => items.some((t) => (t.level || 'B1') === l))
  const category = categories.includes(filters.category) ? filters.category : ''
  const level = levels.includes(filters.level) ? filters.level : ''
  const filtered = items
    .map((v, i) => ({ ...v, i }))
    .filter(
      (v) =>
        (!category || category === (v.category || 'Công việc')) &&
        (!type || (type === 'audio' ? !!v.audio : !v.audio)) &&
        (!level || level === (v.level || 'B1')) &&
        (!unfinished || !done.includes(v.id)) &&
        (!query ||
          fold([v.title, v.source, v.question, v.text, v.phrase, v.meaning].join(' ')).includes(
            fold(query),
          )),
    )
  const pending = filtered.filter((v) => !done.includes(v.id))
  const choices = pending.length ? pending : filtered
  function launch(v, mode) {
    select(
      v.i,
      mode,
      filtered.map((x) => x.i),
    )
  }
  return (
    <section className="shelf" aria-label={ui("Kho bài nói")}>
      <div className="shelfLead">
        <div>
          <h2>{ui("Kho bài nói")}</h2>
          <p>
            {loading
              ? ui("Đang nạp bài học…")
              : ui('{total} bài · {audio} bản thu gốc · {done} đã học', {
                total: items.length,
                audio: items.filter((v) => v.audio).length,
                done: items.filter((v) => done.includes(v.id)).length,
              })}
          </p>
        </div>
        <button
          className="primary"
          disabled={loading || !choices.length}
          onClick={() => launch(choices[Math.floor(Math.random() * choices.length)], 'answer')}
        >
          <Shuffle size={17} />
          {ui("Hỏi tôi một câu")}
        </button>
      </div>
      <div className="shelfFilter">
        <label className="shelfSearch">
          <Search size={18} />
          <input
            type="search"
            aria-label={ui("Tìm bài nói")}
            placeholder={ui("Tìm câu hỏi, cụm từ, tên sách…")}
            value={query}
            onChange={(e) => patch({ query: e.target.value })}
          />
        </label>
        <select
          value={category}
          aria-label={ui("Chủ đề bài nói")}
          onChange={(e) => patch({ category: e.target.value })}
        >
          <option value="">{ui("Mọi chủ đề")}</option>
          {categories.map((s) => (
            <option key={s}>{s}</option>
          ))}
        </select>
        <select
          value={level}
          aria-label={ui("Trình độ bài nói")}
          onChange={(e) => patch({ level: e.target.value })}
        >
          <option value="">{ui("Mọi trình độ")}</option>
          {levels.map((s) => (
            <option key={s}>{s}</option>
          ))}
        </select>
        <select value={type} aria-label={ui("Loại bài nói")} onChange={(e) => patch({ type: e.target.value })}>
          <option value="">{ui("Mọi loại bài")}</option>
          <option value="audio">{ui("Có bản thu gốc")}</option>
          <option value="text">{ui("Đoạn mẫu")}</option>
        </select>
      </div>
      <div className="shelfStats">
        <strong>{ui('{count} bài phù hợp', { count: filtered.length })}</strong>
        <label>
          <input
            type="checkbox"
            checked={unfinished}
            onChange={(e) => patch({ unfinished: e.target.checked })}
          />
          {ui("Chưa hoàn tất")}
        </label>
      </div>
      {!filtered.length && (
        <button className="bordered" onClick={() => setFilters(defaultFilters)}>
          {ui("Xóa bộ lọc")}
        </button>
      )}
      <div className="lessonGrid">
        {!loading &&
          filtered.map((v) => (
            <article key={v.id}>
              <div className="shelfMeta">
                {v.audio ? <Headphones size={17} /> : <BookOpen size={17} />} {v.level || 'B1'} ·{' '}
                {v.category || ui('Công việc')}
                {done.includes(v.id) && <CheckCircle2 size={18} aria-label={ui("Đã hoàn tất")} />}
              </div>
              <h3>{v.title}</h3>
              <p lang="en">{v.question}</p>
              <small>{v.source || 'Speakly'}</small>
              <div className="lessonControls">
                <button onClick={() => launch(v, 'answer')}>
                  <Mic size={16} />
                  {ui("Tự trả lời")}
                </button>
                <button onClick={() => launch(v, 'model')}>
                  <AudioLines size={16} />
                  {ui("Nghe nhại")}
                </button>
                {v.audio && <button onClick={() => launch(v, 'dictation')}>{ui("Nghe chép")}</button>}
              </div>
            </article>
          ))}
      </div>
    </section>
  )
}
export const defaultFilters = { category: '', type: '', level: '', query: '', unfinished: false }
export function QuickDictation({ item, onNext, listen, rate, playing, off, setRate }) {
  const ui = useUiText()
  const [typed, edit] = useState(''),
    [score, grade] = useState(null)
  const check = (e) => {
    e.preventDefault()
    if (typed.trim()) {
      off()
      grade(scoreListening(item.text, typed))
    }
  }
  return (
    <section className="miniDict">
      <h3>{ui("Nghe và chép lại lời nói")}</h3>
      <div className="tools">
        <button className="sample" onClick={() => listen('drillDictation', '', item.audio, rate)}>
          <Volume2 size={18} />
          {playing === 'drillDictation' ? ui("Dừng phát") : ui("Phát bản thu")}
        </button>
        <select
          aria-label={ui("Tốc độ nghe chép")}
          className="readSpeed"
          value={rate}
          onChange={(e) => {
            off()
            setRate(+e.target.value)
          }}
        >
          {[0.5, 0.75, 1, 1.25].map((n) => (
            <option key={n} value={n}>
              {n}x
            </option>
          ))}
        </select>
      </div>
      <form onSubmit={check}>
        <textarea
          value={typed}
          onChange={(e) => {
            edit(e.target.value)
            grade(null)
          }}
          aria-label={ui("Lời bạn nghe được")}
          maxLength={2200}
          placeholder={ui("Gõ những gì bạn nghe được…")}
          spellCheck={false}
          autoComplete="off"
          lang="en"
        />
        <button type="submit" disabled={!typed.trim()} className="primary">
          {ui("Chấm điểm")}
        </button>
      </form>
      {score && (
        <div className="readingDiff">
          <strong>
            {ui("Khớp")} {score.score}% · Thiếu {score.totals.missing} {ui("· Khác")} {score.totals.wrong} {ui("· Thừa")}{' '}
            {score.totals.extra}
          </strong>
          <div className="edits" lang="en">
            {score.edits.map(({ type, expected, actual }, i) => (
              <span key={i} className={type}>
                {type === 'correct' ? (
                  actual
                ) : (
                  <>
                    {actual && <del>{actual}</del>} {expected && <ins>{expected}</ins>}
                  </>
                )}
              </span>
            ))}
          </div>
          <p lang="en">{item.text}</p>
          <MissedCards edits={score.edits} lines={[item.text]} source={item.title} />
          <button className="keyLink" onClick={onNext}>
            {ui("Luyện nói đoạn này")}
          </button>
        </div>
      )}
    </section>
  )
}
