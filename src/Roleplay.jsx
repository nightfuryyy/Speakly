import React, { useState } from 'react'
import {
  ArrowLeft,
  ArrowRight,
  BriefcaseBusiness,
  ChevronDown,
  Coffee,
  MessageCircle,
  Pause,
  Plane,
  RotateCcw,
  Volume2,
} from 'lucide-react'
import './roleplay.css'

const scenarios = [
  {
    id: 'cafe',
    icon: Coffee,
    title: 'Gọi món ở quán cà phê',
    summary: 'Hỏi về sữa yến mạch và gọi đồ mang đi.',
    role: 'A barista at a busy neighbourhood cafe',
    goal: 'Order a drink with oat milk and take it to go.',
    prompts: [
      'Hi there! What can I get started for you?',
      'What kind of milk would you like in that?',
      'Is that for here or to go?',
      'Would you like anything to eat with your drink?',
      'What name should I put on the order?',
    ],
  },
  {
    id: 'travel',
    icon: Plane,
    title: 'Đổi chuyến bay',
    summary: 'Tìm chuyến bay khác để vẫn kịp lịch hẹn.',
    role: 'An airline agent helping with a missed connection',
    goal: 'Find an alternative flight that arrives in time for an appointment.',
    prompts: [
      'Hi, I can help you rebook. Where are you trying to go?',
      'What time do you need to be there?',
      'There is one seat this evening. Would a window seat work for you?',
      'Did you check any bags on your first flight?',
      'Where should I send your new boarding pass?',
    ],
  },
  {
    id: 'work',
    icon: BriefcaseBusiness,
    title: 'Báo tiến độ với đồng nghiệp',
    summary: 'Giải thích một vướng mắc và thống nhất bước tiếp theo.',
    role: 'A colleague checking in on a shared project',
    goal: 'Share a progress update, explain a blocker, and agree on the next step.',
    prompts: [
      'How is the project going so far?',
      'What is getting in your way right now?',
      'Is there anything I can take off your plate?',
      'What can we finish by Friday?',
      'When should we check in again?',
    ],
  },
  {
    id: 'custom',
    icon: MessageCircle,
    title: 'Tự tạo tình huống',
    summary: 'Chọn mục tiêu, vai của đối phương và câu mở đầu.',
  },
]

const customFollowUps = [
  'Could you tell me a little more about that?',
  'What would work best for you?',
  'Is there anything else we should consider?',
  'What would you like to do next?',
]

export function Roleplay({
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
  const [scenarioId, setScenarioId] = useState('cafe')
  const [size, setSize] = useState(4)
  const [goal, setGoal] = useState('')
  const [role, setRole] = useState('')
  const [firstQuestion, setFirstQuestion] = useState('')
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

  function reset() {
    off()
    setEntries([])
    setSession(null)
  }

  function exit() {
    off()
    onExit()
  }

  if (!session) {
    return (
      <section className="card roleplay roleplaySetup" aria-label="Thiết lập hội thoại nhập vai">
        <div className="roleplayHeading">
          <h2>Hội thoại nhập vai</h2>
          <button type="button" className="bordered" onClick={exit}>
            <ArrowLeft /> Hội thoại theo chủ đề
          </button>
        </div>
        <form onSubmit={start}>
          <fieldset>
            <legend>Chọn tình huống</legend>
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
                      <strong>{title}</strong>
                      <small>{summary}</small>
                    </span>
                  </div>
                </label>
              ))}
            </div>
          </fieldset>
          {custom && (
            <div className="roleplayFields">
              <label>
                Mục tiêu của bạn
                <input
                  value={goal}
                  onChange={(event) => setGoal(event.target.value)}
                  maxLength={240}
                  required
                  placeholder="VD. Mượn sách ở thư viện"
                />
              </label>
              <label>
                Vai của đối phương
                <input
                  value={role}
                  onChange={(event) => setRole(event.target.value)}
                  maxLength={160}
                  required
                  placeholder="VD. Nhân viên thư viện"
                />
              </label>
              <label>
                Câu mở đầu bằng tiếng Anh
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
              Số lượt
              <select value={size} onChange={(event) => setSize(Number(event.target.value))}>
                {[3, 4, 5].map((turns) => (
                  <option key={turns}>{turns}</option>
                ))}
              </select>
            </label>
            <button
              type="submit"
              className="primary"
              disabled={custom && (!goal.trim() || !role.trim() || !firstQuestion.trim())}
            >
              Bắt đầu <ArrowRight />
            </button>
          </div>
          <p className="roleplayNote">
            {settings.key
              ? 'Chọn nhận xét AI sau mỗi câu trả lời để nhận câu hỏi tiếp nối theo nội dung bạn nói.'
              : 'Bạn có thể ghi âm hoặc nhập câu trả lời. Câu hỏi soạn sẵn dùng được khi không có AI.'}
          </p>
        </form>
      </section>
    )
  }

  const step = entries.length
  if (step === session.size) {
    const answered = entries.filter((entry) => entry.answered).length
    const reviewed = entries.filter((entry) => entry.usage).length
    return (
      <section className="card roleplay roleplayRecap" aria-label="Tổng kết hội thoại">
        <div className="roleplayHeading">
          <div>
            <h2>Tổng kết hội thoại</h2>
            <p>
              {session.title}
              {custom ? ' · ' + session.goal : ''}
            </p>
          </div>
          <button type="button" className="bordered" onClick={exit}>
            <ArrowLeft /> Hội thoại theo chủ đề
          </button>
        </div>
        <p className="roleplayScore">
          {answered}/{session.size} lượt đã trả lời · {reviewed} lượt có góp ý AI
        </p>
        <div className="roleplayEntries">
          {entries.map((entry, index) => (
            <details key={index} open={index === 0}>
              <summary lang="en">{entry.question}</summary>
              {entry.answer ? (
                <p lang="en">{entry.answer}</p>
              ) : (
                <p>{entry.answered ? 'Đã ghi âm. Chưa có bản chép lời.' : 'Đã bỏ qua lượt này.'}</p>
              )}
              {entry.usage && (
                <p>
                  <strong>Cách diễn đạt</strong> {entry.usage}
                </p>
              )}
              {entry.pronunciation && (
                <p>
                  <strong>Phát âm</strong> {entry.pronunciation}
                </p>
              )}
              {entry.suggestion && (
                <p lang="en">
                  <strong lang="vi">Thử nói</strong> {entry.suggestion}
                </p>
              )}
            </details>
          ))}
        </div>
        <div className="roleplayActions">
          <button type="button" className="primary" onClick={reset}>
            <RotateCcw /> Bắt đầu buổi mới
          </button>
        </div>
      </section>
    )
  }

  const previous = entries.at(-1)
  const en = previous?.reply || session.prompts[step]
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
      topic={{
        level: 'B1',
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
          <section className="card roleplay roleplayLive" aria-label="Luyện hội thoại nhập vai">
            <div className="roleplayBanner">
              <div>
                <h2>{session.title}</h2>
                <p>{custom ? session.goal : session.summary}</p>
              </div>
              <p>
                Lượt{' '}
                <strong>
                  {step + 1}/{session.size}
                </strong>
              </p>
            </div>
            <div className="exercise">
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
                  {speaking ? 'Dừng phát' : 'Nghe câu hỏi'}
                </button>
                <label className="rate">
                  {rate}x <ChevronDown size={15} />
                  <select
                    aria-label="Tốc độ câu hỏi"
                    value={rate}
                    disabled={blocked}
                    onChange={(event) => {
                      off()
                      setRate(Number(event.target.value))
                    }}
                  >
                    {[0.5, 0.75, 1, 1.25].map((speed) => (
                      <option key={speed} value={speed}>
                        {speed}x
                      </option>
                    ))}
                  </select>
                </label>
              </div>
              {previous?.reply && (previous.translation || previous.hint) && (
                <details className="roleplayPromptHelp">
                  <summary>Dịch và gợi ý</summary>
                  {previous.translation && <p>{previous.translation}</p>}
                  {previous.hint && <p lang="en">{previous.hint}</p>}
                </details>
              )}
              {practice}
            </div>
            <div className="roleplayActions">
              <button type="button" className="bordered" disabled={blocked} onClick={reset}>
                <ArrowLeft /> Chọn tình huống
              </button>
              <button
                type="button"
                className={answered || last ? 'primary' : 'bordered'}
                disabled={blocked}
                onClick={advance}
              >
                {last ? 'Xem tổng kết' : answered ? 'Lượt tiếp theo' : 'Bỏ qua'} <ArrowRight />
              </button>
            </div>
          </section>
        )
      }}
    </Practice>
  )
}
