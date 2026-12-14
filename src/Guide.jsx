import { useUiText } from './UiLanguage.jsx'
import React, { useState, useEffect, useLayoutEffect, useRef } from 'react'
import { createPortal } from 'react-dom'
import { Bot, Send, X, Trash2, LocateFixed, HelpCircle } from 'lucide-react'
import { manual, localAnswer, askGuide, containsKey } from './guide'
import './guide.css'

// Use only fixed state descriptions. No user input, HTML or media is scraped.
const scenes = [
  ['dialog .keys', 'Đang nạp key và chọn giọng', 'dialog .loadEnv', 'Nạp .env'],
  ['dialog .ytForm', 'Thêm YouTube', 'dialog .ytForm input', 'Link YouTube'],
  ['dialog .filmInput', 'Nhập tệp phim', 'dialog .filmInput label', 'Chọn tệp'],
  ['dialog .batchDialog', 'Nhập hàng loạt', 'dialog .batchDialog label', 'Chọn thư mục'],
  ['dialog .settings', 'Đang cài đặt AI', 'dialog .keyOpen', 'Cấu hình nhiều key'],
  ['dialog .modalTitle', 'Đang mở hộp thoại', 'dialog .modalTitle button', 'Đóng hộp thoại'],
  ['.micHelp', 'Micrô không khả dụng', '.micHelp', 'Xử lý lỗi micrô'],
  ['.recorder.live', 'Đang ghi âm', '.mic', 'Dừng ghi âm'],
  ['.interviewEnd', 'Tổng kết phỏng vấn', '.interviewEnd .bordered', 'Tải ghi chú'],
  ['.roleplaySetup', 'Chọn vai và mục tiêu', '.roleplayChoices', 'Chọn tình huống'],
  ['.roleplayRecap', 'Tổng kết nhập vai', '.roleplayRecap', 'Xem lại'],
  ['.deepQuestion', 'Đã có nhận xét phỏng vấn', '.deepQuestion', 'Câu hỏi tiếp nối'],
  ['.result', 'Đã có nhận xét AI', '.result', 'Xem nhận xét'],
  ['.readingDiff', 'Đã có bản chép lời', '.readingDiff', 'Xem đối chiếu'],
  ['.sttBtn', 'Đã ghi xong, có thể chép lời', '.sttBtn', 'Chép lời'],
  ['.answer textarea', 'Đang nhập câu trả lời', '.answer textarea', 'Nhập câu trả lời'],
  ['.review .actions', 'Đã ghi âm', '.review .actions button', 'Nghe lại'],
  ['.comparison', 'Đã chấm nghe chép', '.edits', 'Đối chiếu từng từ'],
  ['.shelf', 'Kho bài nói', '.shelfFilter', 'Tìm và lọc bài'],
  ['.studyGrid', 'Luyện từ tài liệu', '.studyGrid .readingSetup', 'Chọn bài từ tài liệu'],
  ['.fc-grade', 'Đã lật thẻ', '.fc-grade', 'Chọn lịch ôn'],
  ['.fc-recall', 'Đang gõ đáp án flashcard', '.fc-recall input', 'Gõ đáp án'],
  ['.fc-library', 'Danh sách thẻ', '.fc-search', 'Tìm thẻ'],
  ['.sp-review-grades', 'Đã xem đáp án', '.sp-review-grades', 'Tự đánh giá'],
  ['.roleplayLive', 'Đang nhập vai', '.roleplayLive .sample', 'Nghe lời thoại'],
]
const base = [
  ['.sample', 'Nghe mẫu'],
  ['.tryRole', 'Nhập vai theo mục tiêu'],
  ['.stats', 'Thống kê'],
  ['.filmSelect', 'Chọn phim'],
  ['.dictOptions', 'Tùy chọn bài nghe'],
  ['.interviewConfig', 'Thiết lập phỏng vấn'],
  ['.libraryHeading button', 'Nhập hàng loạt'],
  ['.sp-review-panel', 'Ôn câu đã lưu'],
  ['.readingSetup', 'Chọn bài đọc'],
  ['.fc-add', 'Thêm thẻ'],
  ['.songBanner .primary', 'Nghe bài hát'],
]
const tips = [
  'Luyện từng từ thế nào?',
  'Tôi muốn tự chọn tình huống.',
  'Chuỗi ngày tính thế nào?',
  'Cách luyện một cụm từ?',
  'Làm sao ôn lại lỗi sai?',
  'Cách tập theo mô tả công việc?',
  'Nhập một mùa phim thế nào?',
  'Khi nào cần ôn lại?',
  'Làm sao so giọng mình với mẫu?',
  'Cách học thẻ theo hai chiều?',
  'Luyện nghe qua bài hát thế nào?',
]
function snapshot(screen) {
  const known = scenes.find(([selector]) => document.querySelector(selector))
  return known ? known.slice(1) : ['Đang luyện', ...base[screen]]
}
export function Guide({ screen, settings, dialog, open }) {
  const ui = useUiText()
  const [active, toggle] = useState(false),
    [text, type] = useState(''),
    [log, append] = useState([]),
    [busy, wait] = useState(false)
  const [context, describe] = useState(() => snapshot(screen))
  const [host, setHost] = useState(null)
  const toggleButton = useRef(null)
  const chatInput = useRef(null)
  const restoreToggle = useRef(false)
  const request = useRef(),
    bottom = useRef()
  const online = !!settings.groqConfirmed
  useEffect(() => {
    setHost(dialog ? document.querySelector('dialog') : null)
    const current = () => {
      const next = snapshot(screen)
      describe((prev) => (prev.join() === next.join() ? prev : next))
    }
    current()
    if (!active) return
    const observer = new MutationObserver(current)
    observer.observe(document.body, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['class'],
    })
    return () => observer.disconnect()
  }, [screen, dialog, active])
  useEffect(() => {
    if (active && bottom.current) bottom.current.scrollTop = bottom.current.scrollHeight
  }, [active, log, busy])
  useLayoutEffect(() => {
    if (active) chatInput.current?.focus({ preventScroll: true })
    else if (restoreToggle.current) {
      restoreToggle.current = false
      toggleButton.current?.focus({ preventScroll: true })
    }
  }, [active])
  useEffect(() => () => request.current?.abort(), [settings])
  const [step, selector, label] = context
  const helpTopic = { ai: 11, voice: 11, import: 15, youtube: 15, batch: 6 }[dialog] ?? screen
  const question =
    {
      ai: 'Nạp tệp .env thế nào?',
      voice: 'Nạp tệp .env thế nào?',
      youtube: 'Cách thêm YouTube?',
      import: 'Cần phụ đề nào để thêm phim?',
      batch: tips[6],
    }[dialog] || tips[screen]
  const section = manual[screen][0]
  function closePanel() {
    restoreToggle.current = true
    toggle(false)
  }
  function point() {
    const el = document.querySelector(selector)
    if (!el) return
    closePanel()
    el.scrollIntoView({ behavior: 'smooth', block: 'center' })
    el.classList.add('guided')
    setTimeout(() => el.classList.remove('guided'), 2600)
  }
  function clear() {
    request.current?.abort()
    request.current = null
    append([])
    type('')
    wait(false)
  }
  async function ask(value) {
    const q = value.trim().slice(0, 500)
    if (busy || !q) return
    if (containsKey(q)) {
      type('')
      append((old) => [
        ...old,
        {
          role: 'assistant',
          content: 'Mình đã chặn tin nhắn có vẻ chứa key. Nhập key trong Cài đặt AI.',
        },
      ])
      return
    }
    const state =
      step +
      '. Bước có thể chỉ vị trí: ' +
      label +
      '. Gemini ' +
      (settings.key && settings.provider === 'gemini' ? 'đã cấu hình' : 'chưa cấu hình') +
      '.'
    const message = { role: 'user', content: q, section, online }
    const controller = new AbortController()
    request.current = controller
    append((old) => [...old.slice(-15), message])
    type('')
    wait(true)
    const timer = setTimeout(() => controller.abort(), 20000)
    let answer,
      local = !online,
      note = ''
    try {
      if (online)
        answer = await askGuide(
          settings,
          screen,
          state,
          log.filter((t) => t.online),
          q,
          controller.signal,
        )
    } catch (err) {
      local = true
      note = err.message?.includes('giây') ? err.message : 'Trợ lý AI tạm thời không phản hồi.'
    } finally {
      clearTimeout(timer)
    }
    if (request.current !== controller) return
    if (!answer) answer = localAnswer(q, helpTopic)
    append((old) => [...old, { role: 'assistant', content: answer, local, note, online: !local }])
    wait(false)
  }
  const widget = (
    <div className={'guide ' + (host ? 'guideModal' : '')}>
      <button
        ref={toggleButton}
        hidden={active}
        className="guideToggle"
        aria-label={ui("Trợ lý Speakly")}
        aria-expanded={active}
        aria-controls="speakly-guide-panel"
        onClick={() => toggle(true)}
      >
        <Bot size={23} />
        <span>{ui("Trợ lý")}</span>
      </button>
      <div hidden={!active}>
        <section
          id="speakly-guide-panel"
          className="guidePanel"
          role="region"
          aria-label={ui("Trợ lý Speakly")}
          onKeyDown={(e) => {
            if (e.key === 'Escape' && !e.nativeEvent.isComposing) {
              e.preventDefault()
              e.stopPropagation()
              closePanel()
            }
          }}
        >
          <div className="guideBar">
            <Bot />
            <b>{ui("Trợ lý Speakly")}</b>
            <button aria-label={ui("Xóa trò chuyện")} onClick={clear}>
              <Trash2 size={17} />
            </button>
            <button aria-label={ui("Đóng trợ lý")} onClick={closePanel}>
              <X size={20} />
            </button>
          </div>
          <div className="guideState">
            <strong>{section}</strong> · {step}
          </div>
          <div className="guideLog" ref={bottom} aria-live="polite">
            {!log.length && <div className="guideIntro">{manual[helpTopic][1]}</div>}
            {log.map((m, i) => (
              <div key={i} className={'guideLine ' + m.role}>
                {m.note && <small>{m.note}</small>}
                {m.content}
                {m.local && <small>{ui("Sổ tay trên máy")}</small>}
              </div>
            ))}
            {busy && <small>{ui("Đang trả lời…")}</small>}
          </div>
          <div className="guideActions">
            <button onClick={point}>
              <LocateFixed size={15} />
              {ui(label)}
            </button>
            <button disabled={busy} onClick={() => ask(question)}>
              <HelpCircle size={15} />
              {ui(question)}
            </button>
          </div>
          <div className="guideNote">
            {online ? (
              'Qwen 3.8 · Groq nhận câu hỏi, tối đa 4 tin nhắn gần nhất và trạng thái thao tác. Không gửi key trong chat.'
            ) : (
              <>
                {ui("Đang dùng sổ tay trên máy.")}{' '}
                {!host && (
                  <button
                    onClick={() => {
                      toggle(false)
                      open('voice')
                    }}
                  >
                    {ui("Cài key Groq để hỏi AI")}
                  </button>
                )}
              </>
            )}
          </div>
          <form
            className="guideForm"
            onSubmit={(e) => {
              e.preventDefault()
              ask(text)
            }}
          >
            <input
              ref={chatInput}
              aria-label={ui("Hỏi trợ lý")}
              autoComplete="off"
              placeholder={ui("Bạn cần giúp gì?")}
              value={text}
              maxLength={500}
              onChange={(e) => type(e.target.value)}
            />
            <button aria-label={ui("Gửi câu hỏi")} disabled={busy || !text.trim()}>
              <Send size={18} />
            </button>
          </form>
        </section>
      </div>
    </div>
  )
  return host ? createPortal(widget, host) : widget
}
