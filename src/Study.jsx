import React, { useState, useEffect } from 'react'
import { BookOpen, Play, Pause, Check, ExternalLink, ArrowRight } from 'lucide-react'
import { CardButton } from './CardButton'
import { Reading } from './Reading'
import { FiveMinute } from './FiveMinute'
import { routinePrompts } from './fiveMinuteStore'
import './study.css'
import { SpeakingLibrary, QuickDictation, defaultFilters } from './SpeakingLibrary'

const filtersKey = 'speakly-library-filters'
const doneKey = 'speakly-drills'

// Original exercises. A personal learning pack can supply extra audio and source links.
const lessons = [
  [
    'Công việc hiện tại',
    'What does a typical day at work look like for you?',
    'I start my day by checking what needs to be done. Then I meet with my team to agree on priorities.',
    'Nêu nhiệm vụ chính rồi lấy một ví dụ trong tuần này. Nhấn “start”, “team” và “priorities”.',
    'agree on priorities',
    'thống nhất việc cần ưu tiên',
  ],
  [
    'Một quyết định khó',
    'Tell me about a difficult choice you made at work.',
    'We had to choose between fixing the issue right away and waiting for more information. I weighed up the pros and cons before making a decision.',
    'Nêu hai lựa chọn, tiêu chí quan trọng nhất và kết quả. Ngắt nhẹ sau “information”.',
    'weigh up the pros and cons',
    'cân nhắc ưu và nhược điểm',
  ],
  [
    'Phối hợp với đồng nghiệp',
    'How did you help a teammate meet a deadline?',
    'A colleague was struggling to finish a report. I took over the final checks so we could send it on time.',
    'Kể cụ thể mình đã làm gì. Chú ý các âm cuối trong “checks” và “send”.',
    'meet a deadline',
    'hoàn thành đúng hạn',
  ],
  [
    'Giải thích công nghệ',
    'Which tool makes your job easier, and how does it help?',
    'We used to copy the numbers by hand. Now a simple tool checks each entry and flags mistakes for us.',
    'Giải thích cho người ngoài chuyên môn bằng một ví dụ trước và sau khi dùng công cụ.',
    'by hand',
    'bằng tay, thủ công',
  ],
  [
    'Học từ sai lầm',
    'What would you do differently if you faced the same problem again?',
    'I once sent the wrong file to a client. I called her to explain the mistake and sent the correct version. Now I check each attachment before I hit send.',
    'Kể sự việc, cách khắc phục và thay đổi sau đó. Đọc rõ âm cuối của “sent”.',
    'the correct version',
    'phiên bản chính xác',
  ],
  [
    'Điểm mạnh có dẫn chứng',
    'What is a strength your teammates value in you?',
    'I stay calm under pressure. Last week, I helped two teammates settle a disagreement by asking each of them what mattered most.',
    'Dùng một phẩm chất và một ví dụ thật. Nhấn “calm”, “pressure” và “most”.',
    'stay calm under pressure',
    'giữ bình tĩnh khi chịu áp lực',
  ],
  [
    'Động lực ứng tuyển',
    'Why are you interested in working for this company?',
    'I like the way your team listens to customers. In my current role, I turn customer feedback into small changes that make our service easier to use.',
    'Liên hệ một điểm cụ thể của công ty với đóng góp bạn có thể mang lại.',
    'in my current role',
    'trong công việc hiện tại',
  ],
  [
    'Khi nghe chưa rõ',
    'How did you handle a misunderstanding in English?',
    'I thought the meeting was on Thursday, but I wasn’t sure. I asked the client to confirm the date and repeated it back to her.',
    'Kể lại một lần cần làm rõ ý. Tập phân biệt “thought” và “Thursday”.',
    'confirm the date',
    'xác nhận ngày',
  ],
].map(([title, question, text, tip, phrase, meaning], i) => ({
  id: 'work' + i,
  title,
  question,
  text,
  tip,
  phrase,
  meaning,
}))
export const publicRoutineIds = routinePrompts(lessons).map(({ id }) => id)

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
      level: ['A2', 'B1', 'B2'].includes(item.level) ? item.level : 'B1',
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
  const hosted = location.hostname.endsWith('.chatgpt.site')
  const personalEndpoint = hosted || ['http://127.0.0.1:4174', 'http://127.0.0.1:4184'].includes(location.origin)
  const [routine, setRoutine] = useState(location.hash === '#nam-phut')
  const [mode, change] = useState(['#tai-lieu', '#kho-bai-noi', '#nam-phut'].includes(location.hash))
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
  const [loading, waiting] = useState(routine && personalEndpoint)
  const [failed, setFailed] = useState(false)
  const [usePublicRoutine, setUsePublicRoutine] = useState(false)
  const [attempt, retry] = useState(0)
  const [dictation, transcribe] = useState(false)
  const [items, load] = useState(lessons)
  const [index, pick] = useState(0)
  const [answer, speak] = useState(false)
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
    if (!mode || items !== lessons || !personalEndpoint || (routine && usePublicRoutine)) return
    const ctrl = new AbortController()
    setFailed(false)
    waiting(true)
    fetch('/__speakly/study', {
      method: 'POST',
      headers: { 'x-speakly': 'personal' },
      credentials: 'same-origin',
      redirect: 'error',
      cache: 'no-store',
      signal: ctrl.signal,
    })
      .then((r) => {
        if (!r.ok) throw Error()
        return r.json()
      })
      .then((data) => {
        if (!ctrl.signal.aborted) {
          load(pack(data, true))
          waiting(false)
        }
      })
      .catch(() => {
        if (!ctrl.signal.aborted) setFailed(true)
      })
      .finally(() => {
        if (!ctrl.signal.aborted) waiting(false)
      })
    return () => ctrl.abort()
  }, [mode, items, attempt, personalEndpoint, routine, usePublicRoutine])
  function switchMode(value, library = false) {
    setRoutine(false)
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
    try {
      if (file.size > 16000000) throw Error()
      const next = pack(JSON.parse(await file.text()))
      off()
      pick(0)
      setFailed(false)
      load(next)
      waiting(false)
      setFilters(defaultFilters)
      queue([])
      transcribe(false)
      warn('')
      speak(false)
    } catch {
      warn('Hãy chọn đúng gói bài học Speakly dạng JSON, tối đa 16 MB.')
    }
  }
  const item = items[index] || items[0]
  function select(i, kind = 'model', order = []) {
    switchMode(true)
    queue(order)
    speak(kind === 'answer')
    transcribe(kind === 'dictation')
    pick(i)
    window.scrollTo({ top: 0 })
  }
  function advance() {
    const pos = sequence.indexOf(index)
    const next = pos < 0 ? (index + 1) % items.length : sequence[(pos + 1) % sequence.length]
    select(next, answer ? 'answer' : dictation && items[next]?.audio ? 'dictation' : 'model', sequence)
  }
  function saveDone(ids) {
    mark(ids)
    try {
      localStorage.setItem(doneKey, JSON.stringify(ids))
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
  const tabs = (
    <>
      {mode && failed && !routine && (
        <p role="alert">
          Chưa tải được kho cá nhân. Bạn có thể luyện tạm với các bài có sẵn.{' '}
          <button className="keyLink" onClick={() => retry((n) => n + 1)}>
            Tải lại kho bài
          </button>
        </p>
      )}
      <div className="studySwitch">
        <button aria-pressed={!mode} onClick={() => switchMode(false)}>
          Bài đọc
        </button>
        <button aria-pressed={mode && browse} onClick={() => switchMode(true, true)}>
          Kho bài nói
        </button>
        <button aria-pressed={mode && !browse && !routine} onClick={() => switchMode(true)}>
          <BookOpen size={16} />
          Tài liệu của tôi
        </button>
      </div>
    </>
  )
  if (routine) {
    const upload = (
      <label className="fiveMinuteImport">
        Nạp gói bài học JSON
        <input type="file" accept=".json" onChange={importPack} />
      </label>
    )
    return (
      <>
        {tabs}
        {loading ? (
          <section className="card fiveMinute fiveMinuteBody">
            <p role="status">Đang nạp kho bài nói…</p>
            <button className="bordered" onClick={() => {
              setUsePublicRoutine(true)
              waiting(false)
            }}>Dùng bài có sẵn</button>
            {upload}
          </section>
        ) : (
          <>
            <FiveMinute {...props} items={items} />
            {items === lessons && (
              <div className="fiveMinute">
                {failed && <p role="status">Chưa tải được kho cá nhân. Bạn có thể luyện với bài có sẵn.</p>}
                {personalEndpoint && (failed || usePublicRoutine) && (
                  <button className="bordered" onClick={() => {
                    setUsePublicRoutine(false)
                    retry((n) => n + 1)
                  }}>Tải lại kho bài</button>
                )}
                {upload}
              </div>
            )}
          </>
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
        <SpeakingLibrary {...{ items, done, select, filters, setFilters, loading }} />
      </>
    )
  if (loading)
    return (
      <>
        {tabs}
        <p role="status">Đang nạp bài học…</p>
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
          <div className="grid reading studyGrid">
            <section className="card training">
              <div className="readingHero">
                <div>
                  <span>
                    {item.level || 'B1'} · {item.category || 'Công việc'} · Bài {index + 1}/
                    {items.length}
                  </span>
                  <h2>{dictation ? 'Nghe chép từ tài liệu' : item.title}</h2>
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
                    Nghe nhại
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
                    Tự trả lời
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
                      Nghe chép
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
                          ? 'Dừng phát'
                          : answer
                            ? 'Nghe câu hỏi'
                            : item.audio
                              ? 'Nghe bản gốc'
                              : 'Nghe mẫu'}
                      </button>
                      <select
                        className="readSpeed"
                        aria-label="Tốc độ đọc"
                        value={rate}
                        disabled={blocked}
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
                    {voice !== 'device' && (
                      <small>
                        Giọng đọc {voice === 'gemini' ? 'Gemini' : 'Groq'} nhận văn bản khi bấm nghe.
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
                        Nghe mẫu rồi nghe mình
                      </button>
                    )}
                    {practice}
                  </>
                )}
                <div className="studyBottom">
                  <button disabled={blocked} className="bordered" onClick={() => advance()}>
                    Bỏ qua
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
                    {answer ? 'Hoàn tất bài' : 'Luyện trả lời'}
                    <ArrowRight size={16} />
                  </button>
                </div>
              </div>
            </section>
            <aside>
              <section className="card readingSetup">
                <h2>{items === lessons ? 'Lộ trình công việc' : 'Gói bài học cá nhân'}</h2>
                <small>
                  <Check size={14} /> {items.filter((v) => done.includes(v.id)).length}/{items.length}{' '}
                  bài đã hoàn tất
                </small>
                <select
                  aria-label="Chọn bài từ tài liệu"
                  disabled={blocked}
                  value={index}
                  onChange={(e) => select(+e.target.value)}
                >
                  {items.map((v, i) => (
                    <option key={v.id} value={i}>
                      {done.includes(v.id) ? '✓ ' : ''}
                      {i + 1}. {v.title}
                    </option>
                  ))}
                </select>
                {!dictation && (
                  <>
                    <p>{item.tip}</p>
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
                  Xem kho bài nói
                </button>
                <label className="studyImport">
                  Nạp gói bài học JSON
                  <input
                    aria-label="Nạp gói bài học JSON"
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
