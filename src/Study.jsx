import { cefrLabel } from './cefrLabel.js'
import { saveProgressGroup } from './progress.js'
import { Select, SpeedSelect } from './Select.jsx'
import { useUiText } from './UiLanguage.jsx'
import React, { useState, useEffect, useRef } from 'react'
import { BookOpen, Play, Pause, Check, ExternalLink, ArrowRight } from 'lucide-react'
import { CardButton } from './CardButton'
import { Reading } from './Reading'
import { FiveMinute } from './FiveMinute'
import { useLessonPosition } from './lessonPosition'
import { useContent } from './Curriculum'
import { studySupport } from './studyLessons.js'
import './study.css'
import { SpeakingLibrary, QuickDictation, defaultFilters } from './SpeakingLibrary'

const filtersKey = 'speakly-library-filters'
const doneKey = 'speakly-drills'

function pack(data, personal = false) {
  if (
    data?.format !== 'speakly-study-1' ||
    !Array.isArray(data.lessons) ||
    !data.lessons.length ||
    data.lessons.length > 100
  )
    throw Error()
  return data.lessons.map((item, i) => {
    const { title, question, text, tip, phrase, meaning, source, url, audio } = item
    if (
      ![title, question, text, tip, phrase, meaning].every(
        (v) => typeof v === 'string' && v.trim() && v.length <= 1800,
      )
    )
      throw Error()
    if ((audio != null && typeof audio !== 'string') || (url != null && typeof url !== 'string'))
      throw Error()
    if (audio && !/^data:audio\/mpeg;base64,[A-Za-z0-9+/=]+$/.test(audio)) throw Error()
    if (url && !/^https:\/\/(drive|docs)\.google\.com\//.test(url)) throw Error()
    const content = JSON.stringify([title, question, text])
    let hash = 2166136261
    for (let j = 0; j < content.length; j++) {
      hash = Math.imul(hash ^ content.charCodeAt(j), 16777619)
    }
    return {
      id: 'item-' + (hash >>> 0).toString(36) + '-' + i,
      legacyId: 'item' + i + '-' + title,
      category: typeof item.category === 'string' ? item.category : 'Công việc',
      level: ['A1', 'A2', 'B1', 'B2'].includes(item.level) ? item.level : 'B1',
      title,
      question,
      text,
      tip,
      phrase,
      meaning,
      source:
        typeof source !== 'string'
          ? ''
          : personal
            ? source.replace(/^Speaking (2021|6\.5) ·/, 'Ngọc Bách · Speaking $1 ·')
            : source,
      url,
      audio,
    }
  })
}
export function Study(props) {
  const ui = useUiText()
  const { lesson: lessons } = useContent()
  const [personalEndpoint, setPersonalEndpoint] = useState(false)
  const { routine } = props
  const [mode, change] = useState(routine || ['#tai-lieu', '#kho-bai-noi'].includes(location.hash))
  const [browse, show] = useState(location.hash === '#kho-bai-noi')
  const [filters, setFilters] = useState(() => {
    try {
      const stored = JSON.parse(localStorage.getItem(filtersKey))
      const validated = { ...defaultFilters }
      for (const [field, fallback] of Object.entries(defaultFilters)) {
        const value = stored?.[field]
        if (typeof value === typeof fallback && (typeof value !== 'string' || value.length <= 100))
          validated[field] = value
      }
      return validated
    } catch {
      return defaultFilters
    }
  })
  const [sequence, queue] = useState([])
  const [loading, waiting] = useState(false)
  const [failed, setFailed] = useState(false)
  const [usePublicRoutine, setUsePublicRoutine] = useState(false)
  const [attempt, retry] = useState(0)
  const [dictation, transcribe] = useState(false)
  const [personal, load] = useState(null)
  const [pendingPack, setPendingPack] = useState(null)
  const engaged = useRef(false)
  const interaction = {
    onClickCapture: () => { engaged.current = true },
    onChangeCapture: () => { engaged.current = true },
  }
  const items = personal ?? lessons
  const [index, pick] = useState(0)
  const [answer, speak] = useState(false)
  useLessonPosition(mode && !routine && !browse ? 'lesson' : null, lessons, personal ? -1 : index,
    Number(answer), props.catalogPending, (slot, isAnswer) => {
      engaged.current = true
      pick(slot)
      speak(Boolean(isAnswer))
    })
  const [error, warn] = useState('')
  const [done, mark] = useState(() => {
    try {
      const v = JSON.parse(localStorage.getItem(doneKey))
      if (Array.isArray(v)) return v
    } catch {}
    return []
  })
  const { Practice, settings, listen, off, playing, rate, setRate, open, onRecord } = props
  useEffect(() => {
    try {
      localStorage.setItem(filtersKey, JSON.stringify(filters))
    } catch {}
  }, [filters])
  useEffect(() => {
    if (items === lessons) return
    const ids = new Map(items.map(({ legacyId, id }) => [legacyId, id]))
    if (done.some((id) => ids.has(id))) saveDone([...new Set(done.map(id => ids.get(id) ?? id))])
  }, [items, done])
  useEffect(() => {
    if (!mode || personal || pendingPack || (routine && usePublicRoutine) || location.protocol === 'file:' || window.speaklyAudio) return
    const ctrl = new AbortController()
    const options = {
      headers: { 'x-speakly': 'personal' },
      credentials: 'same-origin',
      referrerPolicy: 'no-referrer',
      redirect: 'error',
      cache: 'no-store',
      signal: ctrl.signal,
    }
    setFailed(false)
    setPersonalEndpoint(false)
    async function loadPersonalStudy() {
      // Built-in lessons stay visible until the server explicitly offers a private pack.
      const available = await fetch('/speakly-capabilities.json', options)
        .then((r) => r.ok && /^application\/json\b/i.test(r.headers.get('content-type') || '') && r.json())
        .then((caps) => caps?.personalStudy === true)
        .catch(() => false)
      if (!available || ctrl.signal.aborted) return
      setPersonalEndpoint(true)
      waiting(true)
      try {
        const response = await fetch('/__speakly/study', { ...options, method: 'POST' })
        if (!response.ok) throw Error()
        const data = pack(await response.json(), true)
        if (!ctrl.signal.aborted) {
          if (engaged.current) setPendingPack(data)
          else applyPersonalPack(data)
        }
      } catch {
        if (!ctrl.signal.aborted) setFailed(true)
      } finally {
        if (!ctrl.signal.aborted) waiting(false)
      }
    }
    void loadPersonalStudy()
    return () => ctrl.abort()
  }, [mode, personal, pendingPack, attempt, routine, usePublicRoutine])
  function applyPersonalPack(data) {
    off()
    pick(0)
    queue([])
    speak(false)
    transcribe(false)
    setPendingPack(null)
    load(data)
  }
  function retryPersonalPack() {
    retry((n) => n + 1)
  }
  function switchMode(value, library = false) {
    show(library)
    waiting(false)
    off()
    change(value)
    try {
      history.replaceState(
        null,
        '',
        location.pathname +
          location.search +
          (library ? '#kho-bai-noi' : value ? '#tai-lieu' : '#luyen-doc'),
      )
    } catch {}
  }
  async function importPack(e) {
    const file = e.target.files?.[0]
    e.target.value = ''
    if (!file) return
    engaged.current = true
    try {
      if (file.size > 16000000) throw Error()
      const next = pack(JSON.parse(await file.text()))
      off()
      pick(0)
      setFailed(false)
      setPendingPack(null)
      load(next)
      waiting(false)
      setFilters(defaultFilters)
      queue([])
      transcribe(false)
      warn('')
      speak(false)
    } catch {
      warn(ui('Hãy chọn đúng gói bài học Speakly dạng JSON, tối đa 16 MB.'))
    }
  }
  const item = items[index] || items[0]
  const support = !personal && studySupport(item, index)
  function select(i, kind = 'model', order = []) {
    engaged.current = true
    switchMode(true)
    queue(order)
    speak(kind === 'answer')
    transcribe(kind === 'dictation')
    pick(i)
    window.scrollTo({ top: 0, behavior: 'instant' })
  }
  function advance() {
    const pos = sequence.indexOf(index)
    const next = pos < 0 ? (index + 1) % items.length : sequence[(pos + 1) % sequence.length]
    select(next, answer ? 'answer' : dictation && items[next]?.audio ? 'dictation' : 'model', sequence)
  }
  function saveDone(ids) {
    mark(ids)
    try {
      saveProgressGroup(doneKey, ids)
    } catch {}
  }
  function complete() {
    const ids = [...new Set([...done, item.id])]
    saveDone(ids)
    if (sequence.length && sequence.every((i) => ids.includes(items[i]?.id))) switchMode(true, true)
    else advance()
  }
  const voice = answer || !item.audio ? settings.voice || 'device' : 'device'
  const line = answer ? item.question : item.text
  function pendingNotice(blocked = false) {
    return mode && pendingPack && (
      <button className="keyLink" disabled={blocked} onClick={() => applyPersonalPack(pendingPack)}>
        {ui("Dùng gói bài học cá nhân")}
      </button>
    )
  }
  const tabs = (
    <>
      {mode && failed && !routine && (
        <p role="alert">
          {ui("Chưa tải được kho cá nhân. Bạn có thể luyện tạm với các bài có sẵn.")}{' '}
          <button className="keyLink" onClick={retryPersonalPack}>
            {ui("Tải lại kho bài")}
          </button>
        </p>
      )}
      <div className="studySwitch">
        <button aria-pressed={!mode} onClick={() => switchMode(false)}>
          {ui("Bài đọc")}
        </button>
        <button aria-pressed={mode && browse} onClick={() => switchMode(true, true)}>
          {ui("Kho bài nói")}
        </button>
        <button aria-pressed={mode && !browse && !routine} onClick={() => switchMode(true)}>
          <BookOpen size={16} />
          {ui("Tài liệu của tôi")}
        </button>
      </div>
    </>
  )
  if (routine) {
    const upload = (
      <label className="fiveMinuteImport">
        {ui("Nạp gói bài học JSON")}
        <input type="file" accept=".json" onChange={importPack} />
      </label>
    )
    return (
      <>
        {loading && <p role="status">{ui("Đang nạp kho bài nói…")}</p>}
        <div {...interaction}>
          <FiveMinute {...props} items={items} offerPack={pendingNotice} />
        </div>
        {items === lessons && (
          <div className="fiveMinute">
            {loading && <button className="bordered" onClick={() => {
              setUsePublicRoutine(true)
              waiting(false)
            }}>{ui("Dùng bài có sẵn")}</button>}
            {failed && <p role="status">{ui("Chưa tải được kho cá nhân. Bạn có thể luyện với bài có sẵn.")}</p>}
            {personalEndpoint && (failed || usePublicRoutine) && (
              <button className="bordered" onClick={() => {
                setUsePublicRoutine(false)
                retryPersonalPack()
              }}>{ui("Tải lại kho bài")}</button>
            )}
            {upload}
          </div>
        )}
        {error && <p role="alert">{error}</p>}
      </>
    )
  }
  if (!mode)
    return (
      <>
        {tabs}
        <Reading {...props} />
      </>
    )
  if (browse)
    return (
      <>
        {tabs}
        {pendingNotice()}
        <div {...interaction}>
          <SpeakingLibrary {...{ items, done, select, filters, setFilters, loading }} />
        </div>
      </>
    )
  return (
    <Practice
      key={item.id + answer + dictation}
      reading
      chat={answer}
      sample={answer ? null : line}
      en={answer ? line : undefined}
      topic={{
        level: item.level || 'B1',
        role: 'a friendly speaking tutor',
        goal: 'Help me give a clear answer with a reason and a personal example.',
      }}
      {...{ settings, listen, off, playing, rate, open, onRecord, voice }}
    >
      {({ practice, blocked, clip }) => (
        <>
          {tabs}
          {pendingNotice(blocked)}
          {loading && <p role="status">{ui("Đang nạp bài học…")}</p>}
          <div {...interaction} className="grid reading studyGrid" data-guide-key={[!!personal, index, answer, dictation].join(':')}>
            <section className="card training">
              <div className="readingHero">
                <div>
                  <span>
                    {cefrLabel(item.level || 'B1')} · {ui(item.category || 'Công việc')} · {ui('Bài')} {index + 1}/
                    {items.length}
                  </span>
                  <h2>{dictation ? ui("Nghe chép từ tài liệu") : ui(item.title)}</h2>
                </div>
                <BookOpen />
              </div>
              <div className="readingBody">
                <div className="modes">
                  <button
                    disabled={blocked}
                    aria-pressed={!answer && !dictation}
                    onClick={() => {
                      off()
                      transcribe(false)
                      speak(false)
                    }}
                  >
                    {ui("Shadowing")}
                  </button>
                  <button
                    disabled={blocked}
                    aria-pressed={answer}
                    onClick={() => {
                      off()
                      transcribe(false)
                      speak(true)
                    }}
                  >
                    {ui("Tự trả lời")}
                  </button>
                  {item.audio && (
                    <button
                      disabled={blocked}
                      aria-pressed={dictation}
                      onClick={() => {
                        off()
                        speak(false)
                        transcribe(true)
                      }}
                    >
                      {ui("Nghe chép")}
                    </button>
                  )}
                </div>
                {dictation ? (
                  <QuickDictation
                    {...{ item, listen, rate, playing, off, setRate }}
                    onNext={() => {
                      off()
                      transcribe(false)
                    }}
                  />
                ) : (
                  <>
                    <p className="studyLine" lang="en">
                      {line}
                    </p>
                    {support && (
                      <details className="lessonAid" key={item.id + answer}>
                        <summary>{ui(answer ? 'Xem nghĩa và gợi ý mở đầu' : 'Xem nghĩa tiếng Việt')}</summary>
                        <p lang="vi">{answer ? support.question : support.text}</p>
                        {answer && <p lang="en">{support.starter}…</p>}
                      </details>
                    )}
                    <div className="tools">
                      <button
                        className="sample"
                        disabled={blocked}
                        onClick={() =>
                          listen('drill', line, answer ? null : item.audio, rate, false, { voice })
                        }
                      >
                        {playing === 'drill' ? <Pause /> : <Play />}
                        {playing === 'drill'
                          ? ui("Dừng phát")
                          : answer
                            ? ui("Nghe câu hỏi")
                            : item.audio
                              ? ui("Nghe bản gốc")
                              : ui("Nghe mẫu")}
                      </button>
                      <SpeedSelect label={ui("Tốc độ đọc")} {...{ rate, setRate, off }} disabled={blocked} />
                    </div>
                    {voice !== 'device' && (
                      <small>
                        {ui('{provider} nhận văn bản khi bấm nghe.', { provider: voice === 'gemini' ? 'Gemini' : 'Groq' })}
                      </small>
                    )}
                    {clip && !answer && (
                      <button
                        className="compareAB"
                        disabled={blocked}
                        onClick={() =>
                          listen('drillCombo', line, item.audio, rate, false, {
                            voice,
                            after: clip.url,
                          })
                        }
                      >
                        {ui("Nghe mẫu rồi nghe lại")}
                      </button>
                    )}
                    {practice}
                  </>
                )}
                <div className="studyBottom">
                  <button disabled={blocked} className="bordered" onClick={() => advance()}>
                    {ui("Bỏ qua")}
                  </button>
                  <button
                    disabled={blocked}
                    className="primary"
                    onClick={() => {
                      if (answer) complete()
                      else {
                        off()
                        transcribe(false)
                        speak(true)
                      }
                    }}
                  >
                    {answer ? ui("Hoàn tất bài") : ui("Luyện trả lời")}
                    <ArrowRight size={16} />
                  </button>
                </div>
              </div>
            </section>
            <aside>
              <section className="card readingSetup">
                <h2>{items === lessons ? ui("Bài luyện có sẵn") : ui("Gói bài học cá nhân")}</h2>
                <small>
                  <Check size={14} /> {items.filter((v) => done.includes(v.id)).length}/{items.length}{' '}
                  {ui("bài đã hoàn tất")}
                </small>
                <Select
                  aria-label={ui("Chọn bài từ tài liệu")}
                  disabled={blocked}
                  value={index}
                  onChange={(e) => select(+e.target.value)}
                >
                  {items.map((v, i) => (
                    <option key={v.id} value={i}>
                      {done.includes(v.id) ? '✓ ' : ''}
                      {i + 1}. {ui(v.title)}
                    </option>
                  ))}
                </Select>
                {!dictation && (
                  <>
                    <p>{ui(item.tip)}</p>
                    {item.url && (
                      <a className="keyLink" href={item.url} target="_blank" rel="noreferrer">
                        {item.source} <ExternalLink size={16} />
                      </a>
                    )}
                    <div className="studyTerm">
                      <strong lang="en">{item.phrase}</strong>
                      <p>{item.meaning}</p>
                      <CardButton
                        key={item.id}
                        front={item.phrase}
                        back={item.meaning}
                        source={item.title}
                        example={item.text}
                      />
                    </div>
                  </>
                )}
                <button className="keyLink" disabled={blocked} onClick={() => switchMode(true, true)}>
                  {ui("Xem kho bài nói")}
                </button>
                <label className="studyImport">
                  {ui("Nạp gói bài học JSON")}
                  <input
                    aria-label={ui("Nạp gói bài học JSON")}
                    disabled={blocked}
                    type="file"
                    accept=".json"
                    onChange={importPack}
                  />
                </label>
                {error && <small role="alert">{error}</small>}
              </section>
            </aside>
          </div>
        </>
      )}
    </Practice>
  )
}
