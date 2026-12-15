import { LessonTranslation } from './LessonTranslation'
import { useUiText } from './UiLanguage.jsx'
import { Select, SpeedSelect } from './Select.jsx'
import React, { useState, useEffect, useRef, useLayoutEffect, useMemo } from 'react'
import {
  BriefcaseBusiness,
  ArrowRight,
  RotateCcw,
  Volume2,
  Pause,
  Lightbulb,
  Download,
  Check,
  MessagesSquare,
  ChevronDown,
  Languages,
  SlidersHorizontal,
  ChevronRight,
  Sparkles,
} from 'lucide-react'
import { models, hydrogen, canUseGroqBackup } from './gemini'
import { generateInterviewQuestions } from './coach'
import { VoicePicker } from './Reading'
import { useContent } from './Curriculum'
import { interviewTracks as bundledTracks, interviewLevels } from './interviewBank'
import './interview.css'

const profileKey = 'speakly-interview-profile'
function loadProfile() {
  try {
    const saved = JSON.parse(localStorage.getItem(profileKey)) ?? {}
    const text = (value, max) => (typeof value === 'string' ? value.slice(0, max) : '')
    return {
      trackId: text(saved.trackId, 180) || 'general',
      level: interviewLevels.includes(saved.level) ? saved.level : interviewLevels[0],
      currentJob: text(saved.currentJob, 240),
      title: text(saved.title, 90),
      preferences: text(saved.preferences, 800),
      job: text(saved.job, 1600),
      size: [3, 6].includes(saved.size) ? saved.size : 3,
      remember: saved.remember === true,
    }
  } catch {
    return loadProfile.defaults
  }
}
loadProfile.defaults = {
  trackId: 'general',
  level: interviewLevels[0],
  currentJob: '',
  title: '',
  preferences: '',
  job: '',
  size: 3,
  remember: false,
}

function exportReport(role, entries, ui) {
  const report = [
    role,
    ...entries.map((a, i) =>
      [
        i + 1 + '. ' + a.question,
        a.transcript || a.status,
        a.content,
        a.usage,
        a.pronunciation,
        a.suggestion,
        ui('Gợi ý luyện lại') + ' · ' + ui(a.tip),
      ]
        .filter(Boolean)
        .join('\n'),
    ),
  ].join('\n\n')
  const url = URL.createObjectURL(new Blob([report], { type: 'text/plain;charset=utf-8' }))
  const link = document.createElement('a')
  link.href = url
  link.download = 'Speakly-interview.txt'
  link.click()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
}
export function Interview({ Practice, settings, open, listen, off, playing, rate, setRate, onRecord }) {
  const ui = useUiText()
  const { interview: interviewTracks } = useContent()
  const [model, chooseModel] = useState('')
  const available = settings.available || models
  useEffect(() => chooseModel(''), [settings])
  const primary = available.includes(hydrogen) ? hydrogen : settings.model
  const chosen = available.includes(model) ? model : primary
  const interviewSettings = useMemo(() =>
    settings.provider === 'gemini' ? { ...settings, model: chosen } : settings,
    [settings, chosen],
  )
  const backup = canUseGroqBackup(interviewSettings)
  const [preferred, setVoice] = useState(null)
  const voice = preferred?.settings === settings ? preferred.voice : settings.voice || 'device'
  const [auto, readAuto] = useState(true)
  const [profile] = useState(loadProfile)
  const [trackId, setTrack] = useState(profile.trackId)
  const [level, setLevel] = useState(profile.level)
  const [currentJob, setCurrentJob] = useState(profile.currentJob)
  const [title, setTitle] = useState(profile.title)
  const [preferences, setPreferences] = useState(profile.preferences)
  const [job, setJob] = useState(profile.job)
  const [size, setSize] = useState(profile.size)
  const [remember, setRemember] = useState(profile.remember)
  useEffect(() => {
    try {
      if (remember) {
        localStorage.setItem(
          profileKey,
          JSON.stringify({ trackId, level, currentJob, title, preferences, job, size, remember }),
        )
      }
    } catch {}
  }, [trackId, level, currentJob, title, preferences, job, size, remember])
  const [generated, setGenerated] = useState(null)
  const [generating, setGenerating] = useState(false)
  const [generationError, setGenerationError] = useState('')
  const [entries, store] = useState([])
  const [extra, follow] = useState(null)
  const [step, move] = useState(0)
  const [session, reset] = useState(0)
  const generation = useRef(null)
  const contextPanel = useRef(null)
  // The catalog fallback never changes the saved preference or a session in progress.
  const [sessionTrack, pinTrack] = useState(null)
  const track = sessionTrack ?? interviewTracks.find((t) => t.id === trackId)
    ?? interviewTracks.find((t) => t.id === 'general') ?? bundledTracks[0]
  const role = title.trim() || track.title
  const displayRole = title.trim() || ui(track.title)
  const question = step < size ? extra || (generated?.questions || track.questions)[step] : null
  const previous = extra ? entries.at(-1) : null
  const interview = {
    role,
    track: track.title,
    level,
    currentJob: currentJob.trim(),
    preferences: preferences.trim(),
    job: job.trim(),
    prior: previous && {
      question: previous.question,
      answer: previous.transcript,
    },
  }
  const hasContext = Boolean(
    interview.currentJob || title.trim() || interview.preferences || interview.job,
  )
  const geminiReady = settings.provider === 'gemini' && settings.key && settings.confirmed
  const customProvider = settings.provider === 'compatible'
  const providerName = settings.provider === 'gemini' ? 'Gemini' : customProvider ? 'OpenAI-compatible' : 'OpenRouter'

  useLayoutEffect(() => {
    setGenerating(false)
    return () => {
      const pending = generation.current
      generation.current = null
      pending?.abort()
    }
  }, [interviewSettings])

  function useQuestionBank() {
    if (generated) off()
    setGenerated(null)
    setGenerationError('')
  }

  function changeContext(set, value) {
    set(value)
    useQuestionBank()
  }

  function changeRemember(value) {
    setRemember(value)
    if (!value) {
      try {
        localStorage.removeItem(profileKey)
      } catch {}
    }
  }

  function clearProfile() {
    changeRemember(false)
    setCurrentJob('')
    setTitle('')
    setPreferences('')
    setJob('')
    useQuestionBank()
  }

  async function generate() {
    if (generation.current) return
    if (!geminiReady) {
      open('ai')
      return
    }
    off()
    pinTrack(track)
    const controller = new AbortController()
    generation.current = controller
    setGenerating(true)
    setGenerationError('')
    try {
      const questionSet = await generateInterviewQuestions(interviewSettings, interview, size, controller)
      if (generation.current === controller && !controller.signal.aborted) setGenerated(questionSet)
    } catch (error) {
      if (generation.current === controller) setGenerationError(error.message)
    } finally {
      if (generation.current === controller) {
        generation.current = null
        setGenerating(false)
      }
    }
  }

  function say() {
    listen(
      'interviewer',
      question.en,
      extra || generated || bundledTracks.find(t => t.id === track.id)?.questions[step]?.en !== question.en
        ? null : '/audio/interview/' + track.id + '-' + step + '.mp3',
      rate,
      false,
      { voice },
    )
  }
  useEffect(() => {
    if (auto && question && entries.length > 0) say()
  }, [entries])
  function restart() {
    off()
    setGenerationError('')
    if (generated && sessionTrack?.id !== trackId) setGenerated(null)
    pinTrack(null)
    store([])
    move(0)
    follow(null)
    reset((x) => x + 1)
    window.scrollTo(0, 0)
  }
  if (!question) {
    const answered = entries.filter((e) => e.answered)
    return (
      <section className="card interviewEnd">
        <div className="row">
          <h2>{ui("Tổng kết buổi phỏng vấn")}</h2>
          <button className="bordered" onClick={() => exportReport(displayRole, entries, ui)}>
            <Download />
            {ui("Tải ghi chú")}
          </button>
        </div>
        <p>
          {displayRole} · {ui(level)}
        </p>
        <div className="sessionStats">
          {[
            [answered.length + '/' + entries.length, 'Đã trả lời'],
            [entries.filter((e) => e.reviewed).length, 'Lượt AI góp ý'],
            [entries.length - size, 'Câu hỏi thêm'],
          ].map(([v, label]) => (
            <div key={label}>
              <strong>{v}</strong>
              {ui(label)}
            </div>
          ))}
        </div>
        {entries.map((a, i) => (
          <details key={i} open={i === 0}>
            <summary>
              {i + 1}. {a.question}
            </summary>
            <p>{a.transcript || a.status}</p>
            {a.content && (
              <p>
                <b>{ui("Nội dung")} · </b>
                {a.content}
              </p>
            )}
            {a.usage && (
              <p>
                <b>{ui("Diễn đạt")} · </b>
                {a.usage}
              </p>
            )}
            {a.pronunciation && (
              <p>
                <b>{ui("Phát âm")} · </b>
                {a.pronunciation}
              </p>
            )}
            {a.suggestion && (
              <p>
                <b>{ui("Thử nói")} · </b>
                {a.suggestion}
              </p>
            )}
            <p>
              <b>{ui("Gợi ý luyện lại")} · </b>
              {ui(a.tip)}
            </p>
          </details>
        ))}
        <div className="row">
          <small>{ui("Ghi chú chỉ ở đây cho đến khi bạn rời buổi tập.")}</small>
          <button className="primary" onClick={restart}>
            <RotateCcw />
            {ui("Buổi mới")}
          </button>
        </div>
      </section>
    )
  }
  return (
    <Practice
      key={session + '-' + track.id + '-' + step + '-' + !!extra}
      {...{ interview, open, listen, off, playing, rate, onRecord }}
      settings={interviewSettings}
      voice={voice}
      chat
      en={question.en}
      offlineHint={question.example}
      topic={{ level: 'B1–C1' }}
    >
      {({ practice, blocked, result, text, hasClip, writing, spoken }) => {
        const answered = Boolean(result || text.trim() || hasClip)
        const locked = blocked || generating || answered || entries.length > 0
        function advance(deeper = false) {
          off()
          const entry = {
            question: question.en,
            tip: question.tip,
            answered,
            status: answered ? ui('Đã ghi âm, không có bản chép lời.') : ui('Đã bỏ qua'),
            transcript: result?.transcript || text.trim() || spoken,
            reviewed: Boolean(result),
            usage: result?.usage,
            content: result?.content,
            pronunciation: result?.pronunciation,
            suggestion: result?.suggestion,
          }
          store((prev) => [...prev, entry])
          if (deeper)
            follow({
              en: result.reply,
              vi: result.translation,
              tip: result.hint || 'Trả lời bằng một ví dụ cụ thể và nói rõ phần bạn phụ trách.',
            })
          else {
            follow(null)
            move(step + 1)
          }
          window.scrollTo(0, 0)
        }
        return (
          <div className="grid interview" data-guide-key={[session, track.id, size, step, !!extra, !!generated].join(':')}>
            <section className="card training" inert={generating}
              onClickCapture={() => pinTrack(track)} onChangeCapture={() => pinTrack(track)}>
              <div className="interviewHero">
                <div>
                  <span>
                    <BriefcaseBusiness size={16} />
                    {ui(level)}
                  </span>
                  <h2>{displayRole}</h2>
                  <button className="interviewContextJump" onClick={() => contextPanel.current?.focus()}>
                    <SlidersHorizontal size={14} />
                    {ui("Bối cảnh phỏng vấn")}
                  </button>
                </div>
                <div className="interviewSteps">
                  <b>
                    {extra ? ui('Hỏi sâu') + ' · ' : ''}{ui("Câu")} {step + 1}/{size}
                  </b>
                  <div>
                    {Array.from({ length: size }, (_, i) => (
                      <i key={i} className={i <= step ? 'done' : ''} />
                    ))}
                  </div>
                </div>
              </div>
              <div className="exercise">
                <h3 lang="en" className={question.en.length > 58 ? 'long' : ''}>
                  {question.en}
                </h3>
                <div className="tools">
                  <button className="sample" disabled={blocked} onClick={say}>
                    {playing === 'interviewer' ? <Pause /> : <Volume2 />}
                    {playing === 'interviewer' ? ui("Dừng phát") : ui("Nghe câu hỏi")}
                  </button>
                  <SpeedSelect label={ui("Tốc độ câu hỏi")} {...{ rate, setRate, off }} disabled={blocked} />
                </div>
                <details className="interviewHelp">
                  <summary>
                    <Languages />
                    {ui("Dịch & gợi ý")}<ChevronDown />
                  </summary>
                  <LessonTranslation key={question.en} value={question.vi} />
                  <p>{ui(question.tip)}</p>
                  {question.example && (
                    <p lang="en">
                      <i>{question.example}</i>
                      <button
                        className="keyLink"
                        disabled={blocked}
                        onClick={() => listen('example', question.example, null, rate, false, { voice })}
                      >
                        <Volume2 size={16} />
                        {playing === 'example' ? ui("Dừng phát") : ui("Nghe câu trả lời mẫu")}
                      </button>
                    </p>
                  )}
                </details>
                {extra && !result && (
                  <small className="interviewNote">
                    {ui("Khi nhận xét, AI sẽ xem cả câu hỏi và câu trả lời ngay trước đó.")}
                  </small>
                )}
                {practice}
                {result?.reply && !extra && (
                  <button className="deepQuestion" onClick={() => advance(true)}>
                    <MessagesSquare />
                    {ui("Luyện câu hỏi tiếp nối")}
                    <ChevronRight />
                  </button>
                )}
                {!result && !writing && !hasClip && !blocked && (
                  <small className="interviewNote">
                    {ui("Tối đa 90 giây mỗi câu · Có thể luyện không cần key")}
                  </small>
                )}
              </div>
              <div className="foot row">
                <button onClick={restart} disabled={blocked}>
                  <RotateCcw />
                  {ui("Làm lại")}
                </button>
                <button
                  data-interview-action={answered ? step === size - 1 ? 'summary' : 'next' : undefined}
                  className={answered ? 'primary' : 'skipQ'}
                  disabled={blocked}
                  onClick={() => advance(false)}
                >
                  {!answered ? ui("Bỏ qua") : step === size - 1 ? ui("Xem tổng kết") : ui("Câu tiếp")}
                  <ArrowRight />
                </button>
              </div>
            </section>
            <aside>
              <section className="card interviewConfig" ref={contextPanel} tabIndex={-1}>
                <h2>
                  <SlidersHorizontal />
                  {ui("Thiết lập phỏng vấn")}
                </h2>
                <fieldset disabled={locked}>
                  <div className="interviewContext">
                    <h2>{ui("Bối cảnh phỏng vấn")}</h2>
                    <small>{ui("Các mục dưới đây đều tùy chọn.")}</small>
                    <label>
                      {ui("Công việc hiện tại")}
                      <input
                        placeholder={ui("VD. Kế toán, 2 năm kinh nghiệm")}
                        maxLength={240}
                        value={currentJob}
                        onChange={(e) => changeContext(setCurrentJob, e.target.value)}
                      />
                    </label>
                    <label>
                      {ui("Vị trí ứng tuyển")}
                      <input
                        placeholder={ui("VD. Frontend Developer")}
                        maxLength={90}
                        value={title}
                        onChange={(e) => changeContext(setTitle, e.target.value)}
                      />
                    </label>
                    <label>
                      {ui("Bạn muốn phỏng vấn như thế nào?")}
                      <textarea
                        placeholder={ui("VD. Vòng HR, hỏi thân thiện và đào sâu lý do chuyển ngành.")}
                        maxLength={800}
                        value={preferences}
                        onChange={(e) => changeContext(setPreferences, e.target.value)}
                      />
                    </label>
                    <details>
                      <summary>
                        {ui("Cá nhân hóa với AI")}
                        <ChevronDown />
                      </summary>
                      <label>
                        {ui("Yêu cầu công việc (JD)")}
                        <textarea
                          placeholder={ui("Kỹ năng, nhiệm vụ chính…")}
                          maxLength={1600}
                          value={job}
                          onChange={(e) => changeContext(setJob, e.target.value)}
                        />
                      </label>
                    </details>
                    <label className="agree">
                      <input
                        type="checkbox"
                        checked={remember}
                        onChange={(e) => changeRemember(e.target.checked)}
                      />
                      {ui("Lưu hồ sơ phỏng vấn trên thiết bị này")}
                    </label>
                    {(remember || hasContext) && (
                      <button type="button" className="keyLink" onClick={clearProfile}>
                        {ui("Xóa hồ sơ phỏng vấn")}
                      </button>
                    )}
                  </div>
                  <label>
                    {ui("Chủ đề")}
                    <Select value={track.id} onChange={(e) => {
                      pinTrack(null)
                      changeContext(setTrack, e.target.value)
                    }}>
                      {!interviewTracks.some((t) => t.id === track.id) &&
                        <option value={track.id}>{ui(track.title)}</option>}
                      {interviewTracks.map((t) => (
                        <option value={t.id} key={t.id}>
                          {ui(t.title)}
                        </option>
                      ))}
                    </Select>
                  </label>
                  <label>
                    {ui("Kinh nghiệm")}
                    <Select value={level} onChange={(e) => changeContext(setLevel, e.target.value)}>
                      {interviewLevels.map((v) => (
                        <option key={v} value={v}>{ui(v)}</option>
                      ))}
                    </Select>
                  </label>
                  <span>{ui("Số câu chính")}</span>
                  <div className="modes">
                    {[3, 6].map((n) => (
                      <button
                        key={n}
                        aria-pressed={size === n}
                        onClick={() => size !== n && changeContext(setSize, n)}
                      >
                        {n} {ui("câu")}
                      </button>
                    ))}
                  </div>
                  <div className="interviewGenerate">
                    <button
                      className="bordered"
                      disabled={!hasContext}
                      aria-describedby="interview-context-privacy"
                      onClick={generate}
                    >
                      <Sparkles size={16} />
                      {generating
                        ? ui("Đang tạo câu hỏi…")
                        : geminiReady
                          ? ui(backup ? "Tạo câu hỏi với Gemini hoặc Groq" : "Tạo câu hỏi với Gemini")
                          : ui('Cài đặt Gemini để tạo câu hỏi')}
                    </button>
                    {generated && (
                      <button className="keyLink" onClick={useQuestionBank}>
                        {ui("Dùng câu hỏi có sẵn")}
                      </button>
                    )}
                  </div>
                </fieldset>
                <small id="interview-context-privacy">
                  {customProvider
                    ? ui('Chỉ khi bấm nhận xét, API riêng bạn đã chọn mới nhận hồ sơ phỏng vấn đã điền và câu trả lời dạng văn bản. Không gửi bản ghi. Tránh nhập thông tin riêng tư.')
                    : backup
                    ? ui('Gemini nhận bối cảnh khi tạo câu hỏi, kèm câu trả lời khi nhận xét. Nếu Gemini bận hoặc hết lượt, Groq có thể nhận cùng nội dung dạng văn bản. Tắt dự phòng trong Cài đặt AI. Tránh nhập thông tin riêng tư.')
                    : ui('Khi bạn tạo câu hỏi, Gemini nhận bối cảnh đã điền. Khi bạn yêu cầu nhận xét, {provider} nhận bối cảnh cùng câu trả lời. Tránh nhập thông tin riêng tư.', { provider: providerName })}
                </small>
                <p className="interviewQuestionSource" aria-live="polite">
                  {generated
                    ? ui(generated.provider === 'Groq' ? "Đang dùng bộ câu hỏi Groq" : "Đang dùng bộ câu hỏi Gemini")
                    : ui("Đang dùng bộ câu hỏi có sẵn")}
                  {generated && (
                    <><br />{generated.model === generated.requestedModel
                      ? ui('Mô hình: {model}', generated)
                      : ui('Đã dùng {model} thay cho {requestedModel}.', generated)}</>
                  )}
                </p>
                {generationError && (
                  <p className="interviewGenerationError" role="alert">
                    {ui(generationError)}
                  </p>
                )}
                {locked && !generating && <small>{ui("Chọn “Làm lại” để đổi thiết lập.")}</small>}
                {settings.key && settings.provider === 'gemini' && (
                  <label>
                    {ui("Model cho buổi phỏng vấn")}
                    <Select
                      disabled={blocked || generating}
                      value={model}
                      onChange={(e) => chooseModel(e.target.value)}
                    >
                      <option value="">{ui("Mặc định")} · {primary}</option>
                      {available
                        .filter((m) => m !== primary)
                        .map((m) => (
                          <option key={m}>{m}</option>
                        ))}
                    </Select>
                  </label>
                )}
                <VoicePicker
                  {...{ settings, open, voice }}
                  disabled={blocked || generating}
                  change={(v) => {
                    off()
                    setVoice({ settings, voice: v })
                  }}
                />
                <label className="autoRead">
                  <input type="checkbox" checked={auto} onChange={(e) => readAuto(e.target.checked)} />
                  {ui("Tự đọc câu hỏi tiếp theo")}
                </label>
                <button
                  className="interviewAI"
                  disabled={blocked || generating}
                  onClick={() => open('ai')}
                >
                  {settings.key ? (
                    <>
                      <Check />
                      {settings.provider === 'gemini' ? ui("Cài đặt Gemini") : customProvider ? 'OpenAI-compatible' : 'OpenRouter Free'}
                    </>
                  ) : (
                    ui("Cài đặt AI phỏng vấn")
                  )}
                  <ChevronRight />
                </button>
              </section>
              <section className="tip">
                <h2>
                  <Lightbulb />
                  {ui("Cách trả lời STAR")}
                </h2>
                <p>
                  {ui("Khi kể về một trải nghiệm, hãy nêu bối cảnh, nhiệm vụ, hành động của bạn và kết quả. Chỉ dùng số liệu bạn biết rõ.")}
                </p>
              </section>
            </aside>
          </div>
        )
      }}
    </Practice>
  )
}
