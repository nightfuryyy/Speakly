import { useUiText } from './UiLanguage.jsx'
import { Select, SpeedSelect } from './Select.jsx'
import React, { useState } from 'react'
import {
  ArrowLeft,
  ArrowRight,
  BriefcaseBusiness,
  Coffee,
  MessageCircle,
  Pause,
  Plane,
  RotateCcw,
  Volume2,
} from 'lucide-react'
import './roleplay.css'
import { DialogueLibrary } from './DialogueLibrary'

import { roleplayPresets } from './studyLessons'
import { useContent } from './Curriculum'

const icons = [Coffee, Plane, BriefcaseBusiness]
const customScenario = {
  id: 'custom',
  icon: MessageCircle,
  title: 'Tự tạo tình huống',
  summary: 'Chọn mục tiêu, vai của người đối thoại và câu mở đầu.',
}

// Only offer a model answer when we know the exact prompt. Never put
// unrelated canned advice under a learner’s own role-play or a changed prompt.
const roleplayExamples = [
  ['Could I get an iced latte, please?', 'Do you have oat milk?', 'To go, please.',
    'No, thank you. Just the latte.', 'Please put it under Sam.'],
  ['I need to get to London.', 'By nine tomorrow morning.', 'Yes, a window seat is fine.',
    'Yes, I checked one suitcase.', 'Could you email it to me, please?'],
  ['The first draft is ready.', 'We’re still waiting for the sales figures.',
    'Could you follow up with the sales team?', 'We can finish the slides by Friday.',
    'How about Thursday morning?'],
]
const exampleByPrompt = new Map(roleplayPresets.flatMap((preset, i) =>
  preset.prompts.map((prompt, j) => [prompt, roleplayExamples[i]?.[j]])))

const customFollowUps = [
  'Could you tell me a little more about that?',
  'What would work best for you?',
  'Is there anything else we should consider?',
  'What would you like to do next?',
]

export function Roleplay({
  initialView = 'preset',
  draft,
  Practice,
  settings,
  open,
  listen,
  off,
  playing,
  rate,
  setRate,
  onRecord,
  onExit,
}) {
  const ui = useUiText()
  const { topic } = useContent()
  const scenarios = roleplayPresets.map((preset, i) => ({
    ...(topic[i].preset || preset), icon: icons[i], id: preset.id,
  })).concat(customScenario)
  const [scenarioId, setScenarioId] = useState('cafe')
  const [size, setSize] = useState(4)
  const [goal, setGoal] = useState('')
  const [role, setRole] = useState('')
  const [firstQuestion, setFirstQuestion] = useState('')
  const [view, setView] = useState(initialView)
  const [session, setSession] = useState(null)
  const [entries, setEntries] = useState([])
  const currentScenario = scenarios.find(({ id }) => id === scenarioId)
  const custom = scenarioId === 'custom'
  const voice = settings.voice || 'device'

  function start(event) {
    event.preventDefault()
    if (custom && (!goal.trim() || !role.trim() || !firstQuestion.trim())) return
    off()
    setEntries([])
    setSession(
      custom
        ? {
            ...currentScenario,
            goal: goal.trim(),
            role: role.trim(),
            prompts: [firstQuestion.trim(), ...customFollowUps],
            size,
          }
        : { ...currentScenario, size },
    )
  }

  function startDialogue(dialogue, saved) {
    off()
    setView(saved ? 'saved' : 'create')
    setEntries([])
    setSession({ ...dialogue, size: dialogue.turns.length })
    window.scrollTo(0, 0)
  }

  function reset() {
    off()
    setEntries([])
    setSession(null)
  }

  function exit() {
    off()
    onExit()
  }

  if (!session && view !== 'preset') {
    return <DialogueLibrary initialView={view} {...{ settings, open, draft }} onExit={exit} onStart={startDialogue} />
  }

  if (!session) {
    return (
      <section className="card roleplay roleplaySetup" aria-label={ui("Thiết lập hội thoại nhập vai")}>
        <div className="roleplayHeading">
          <h2>{ui("Hội thoại nhập vai")}</h2>
          <button type="button" className="bordered" onClick={exit}>
            <ArrowLeft /> {ui("Hội thoại theo chủ đề")}
          </button>
        </div>
        <form onSubmit={start}>
          <fieldset>
            <legend>{ui("Chọn tình huống")}</legend>
            <div className="roleplayChoices">
              {scenarios.map(({ id, title, summary, icon: Icon }) => (
                <label key={id}>
                  <input
                    type="radio"
                    name="roleplay-scenario"
                    checked={id === scenarioId}
                    onChange={() => setScenarioId(id)}
                  />
                  <div className="roleplayChoiceText">
                    <Icon size={19} aria-hidden="true" />
                    <span>
                      <strong>{ui(title)}</strong>
                      <small>{ui(summary)}</small>
                    </span>
                  </div>
                </label>
              ))}
            </div>
          </fieldset>
          {custom && (
            <div className="roleplayFields">
              <label>
                {ui("Mục tiêu của bạn")}
                <input
                  value={goal}
                  onChange={(event) => setGoal(event.target.value)}
                  maxLength={240}
                  required
                  placeholder={ui("VD. Mượn sách ở thư viện")}
                />
              </label>
              <label>
                {ui("Vai của người đối thoại")}
                <input
                  value={role}
                  onChange={(event) => setRole(event.target.value)}
                  maxLength={160}
                  required
                  placeholder={ui("VD. Nhân viên thư viện")}
                />
              </label>
              <label>
                {ui("Câu mở đầu bằng tiếng Anh")}
                <input
                  lang="en"
                  value={firstQuestion}
                  onChange={(event) => setFirstQuestion(event.target.value)}
                  maxLength={240}
                  required
                  placeholder="Hi! How can I help you today?"
                />
              </label>
            </div>
          )}
          <div className="roleplayActions">
            <label className="roleplayTurnCount">
              {ui("Số lượt")}
              <Select value={size} onChange={(event) => setSize(Number(event.target.value))}>
                {[3, 4, 5].map((turns) => (
                  <option key={turns}>{turns}</option>
                ))}
              </Select>
            </label>
            <button
              type="submit"
              className="primary"
              disabled={custom && (!goal.trim() || !role.trim() || !firstQuestion.trim())}
            >
              {ui("Bắt đầu")} <ArrowRight />
            </button>
          </div>
          <p className="roleplayNote">
            {settings.key
              ? ui('Chọn nhận xét AI sau mỗi câu trả lời để nhận câu hỏi tiếp nối theo nội dung bạn nói.')
              : ui('Bạn có thể ghi âm hoặc nhập câu trả lời. Câu hỏi soạn sẵn dùng được khi không có AI.')}
          </p>
        </form>
      </section>
    )
  }

  const scripted = view !== 'preset'
  const title = scripted ? session.title : ui(session.title)
  const step = entries.length
  if (step === session.size) {
    const answered = entries.filter((entry) => entry.answered).length
    const reviewed = entries.filter((entry) => entry.reviewed).length
    return (
      <section className="card roleplay roleplayRecap" aria-label={ui("Tổng kết hội thoại")}>
        <div className="roleplayHeading">
          <div>
            <h2>{ui("Tổng kết hội thoại")}</h2>
            <p>
              {title}
              {custom ? ' · ' + session.goal : ''}
            </p>
          </div>
          <button type="button" className="bordered" onClick={exit}>
            <ArrowLeft /> {ui("Hội thoại theo chủ đề")}
          </button>
        </div>
        <p className="roleplayScore">
          {ui('{answered}/{total} lượt đã trả lời · {reviewed} lượt có góp ý AI', { answered, total: session.size, reviewed })}
        </p>
        <div className="roleplayEntries">
          {entries.map((entry, index) => (
            <details key={index} open={index === 0}>
              <summary lang="en">{entry.question}</summary>
              {entry.answer ? (
                <p lang="en">{entry.answer}</p>
              ) : (
                <p>{entry.answered ? ui('Đã ghi âm. Chưa có bản chép lời.') : ui('Đã bỏ qua lượt này.')}</p>
              )}
              {entry.meaning && (
                <p>
                  <strong>{ui("Mục tiêu giao tiếp")}</strong> {entry.meaning}
                </p>
              )}
              {entry.usage && (
                <p>
                  <strong>{ui("Cách diễn đạt")}</strong> {entry.usage}
                </p>
              )}
              {entry.pronunciation && (
                <p>
                  <strong>{ui("Phát âm")}</strong> {entry.pronunciation}
                </p>
              )}
              {entry.suggestion && (
                <p lang="en">
                  <strong lang="vi">{ui("Thử nói")}</strong> {entry.suggestion}
                </p>
              )}
            </details>
          ))}
        </div>
        <div className="roleplayActions">
          <button type="button" className="primary" onClick={reset}>
            <RotateCcw /> {ui("Bắt đầu buổi mới")}
          </button>
        </div>
      </section>
    )
  }

  const previous = entries.at(-1)
  // A saved script stays replayable even after requesting feedback. A generated
  // follow-up must not displace the next line or invalidate its translation.
  const line = scripted ? session.turns[step] : null
  const en = line?.en || previous?.reply || session.prompts[step]
  const last = step === session.size - 1
  const speaking = playing === 'roleplay' || playing === 'loading:roleplay'
  const history = entries.map(({ question, answer }) => ({ question, answer }))

  return (
    <Practice
      key={step}
      {...{
        settings,
        open,
        listen,
        off,
        playing,
        rate,
        onRecord,
        history,
        en,
        last,
        voice,
      }}
      chat
      offlineHint={line?.answer || (!custom && !previous?.reply ? exampleByPrompt.get(en) : null)}
      topic={{
        level: line ? session.level : 'B1',
        role: session.role,
        goal: session.goal,
        roleplay: true,
        roleplayFinal: last,
      }}
    >
      {({ practice, blocked, result, text, spoken, hasClip }) => {
        const answer = result?.transcript || text.trim() || spoken || ''
        const answered = Boolean(answer || hasClip)

        function advance() {
          off()
          setEntries([
            ...entries,
            {
              question: en,
              answer,
              answered,
              reviewed: Boolean(result),
              meaning: result?.meaning,
              usage: result?.usage,
              pronunciation: result?.pronunciation,
              suggestion: result?.suggestion,
              reply: result?.reply,
              translation: result?.translation,
              hint: result?.hint,
            },
          ])
        }

        return (
          <section className="card roleplay roleplayLive" data-guide-key={step} aria-label={ui("Luyện hội thoại nhập vai")}>
            <div className="roleplayBanner">
              <div>
                <h2>{title}</h2>
                {line && <p>{session.level} · {ui('Bạn · {role}', { role: session.learner })}</p>}
                <p>{line || custom ? session.goal : ui(session.summary)}</p>
              </div>
              <p>
                {ui("Lượt")}{' '}
                <strong>
                  {step + 1}/{session.size}
                </strong>
              </p>
            </div>
            <div className="exercise">
              {line && <div className="role">{session.role}</div>}
              <h3 lang="en" aria-live="polite">
                {en}
              </h3>
              <div className="tools">
                <button
                  type="button"
                  className="sample"
                  disabled={blocked}
                  onClick={() => listen('roleplay', en, null, rate, false, { voice })}
                >
                  {speaking ? <Pause /> : <Volume2 />}
                  {speaking ? ui("Dừng phát") : ui("Nghe câu hỏi")}
                </button>
                <SpeedSelect label={ui("Tốc độ câu hỏi")} {...{ rate, setRate, off }} disabled={blocked} />
              </div>
              {line && voice !== 'device' && (
                <small>{ui('{provider} nhận văn bản khi bấm nghe.', { provider: voice === 'gemini' ? 'Gemini' : 'Groq' })}</small>
              )}
              {line ? (
                <details className="roleplayPromptHelp">
                  <summary>{ui('Dịch và gợi ý')}</summary>
                  <p lang="vi">{line.vi}</p>
                  <p lang="en">{line.answer}</p>
                  <p lang="vi">{line.answerVi}</p>
                  <button className="keyLink" disabled={blocked}
                    onClick={() => listen('dialogueAnswer', line.answer, null, rate, false, { voice })}>
                    <Volume2 /> {ui(playing.endsWith('dialogueAnswer') ? 'Dừng phát' : 'Nghe câu trả lời mẫu')}
                  </button>
                </details>
              ) : previous?.reply && (previous.translation || previous.hint) && (
                <details className="roleplayPromptHelp">
                  <summary>{ui("Dịch và gợi ý")}</summary>
                  {previous.translation && <p>{previous.translation}</p>}
                  {previous.hint && <p lang="en">{previous.hint}</p>}
                </details>
              )}
              {practice}
            </div>
            <div className="roleplayActions">
              <button type="button" className="bordered" disabled={blocked} onClick={reset}>
                <ArrowLeft /> {ui(scripted ? view === 'saved' ? 'Hội thoại của tôi' : 'Tạo hội thoại với AI' : 'Chọn tình huống')}
              </button>
              <button
                type="button"
                className={answered || last ? 'primary' : 'bordered'}
                disabled={blocked}
                onClick={advance}
              >
                {last ? ui("Xem tổng kết") : answered ? ui("Lượt tiếp theo") : ui("Bỏ qua")} <ArrowRight />
              </button>
            </div>
          </section>
        )
      }}
    </Practice>
  )
}
