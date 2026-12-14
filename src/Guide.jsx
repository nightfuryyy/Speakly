import { useUiLanguage, useUiText } from './UiLanguage.jsx'
import React, { useState, useEffect, useLayoutEffect, useRef } from 'react'
import { createPortal } from 'react-dom'
import { Bot, Send, X, Trash2, LocateFixed, HelpCircle } from 'lucide-react'
import { manual, guideAdvice, askGuide, containsKey } from './guide'
import { guideFocus, guideLabel, safeGuideContext, recommendGuideStep } from './guideContext.js'
import './guide.css'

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
const planKey = 'speakly-guide-share-plan'
export function Guide({ screen, settings, dialog, open, getLearningState, viewKey }) {
  const ui = useUiText()
  const language = useUiLanguage()
  const [sharePlan, setShare] = useState(() => {
    try { return localStorage.getItem(planKey) !== 'off' } catch { return true }
  })
  function setSharePlan(value) {
    setShare(value)
    // Older remote messages may quote progress. Discard them on opt-out.
    if (!value) clear()
    try { localStorage.setItem(planKey, value ? 'on' : 'off') } catch {}
  }
  const [active, toggle] = useState(false),
    [text, type] = useState(''),
    [log, append] = useState([]),
    [busy, wait] = useState(false)
  const [context, describe] = useState(() => guideFocus(document, screen))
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
      const next = guideFocus(document, screen)
      describe((prev) => (Object.keys(next).every(key => prev[key] === next[key]) &&
        Object.keys(prev).length === Object.keys(next).length ? prev : next))
    }
    current()
    if (!active) return
    let frame
    const observer = new MutationObserver(() => {
      if (frame != null) return
      frame = requestAnimationFrame(() => { frame = undefined; current() })
    })
    observer.observe(document.body, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['class', 'data-guide-step', 'hidden', 'inert'],
    })
    return () => { observer.disconnect(); if (frame != null) cancelAnimationFrame(frame) }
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
  useEffect(() => {
    if (!request.current) return
    request.current.abort()
    request.current = null
    wait(false)
  }, [settings, viewKey, dialog, context.id, context.routine])
  useEffect(() => () => request.current?.abort(), [])
  const { name: step, selector, label } = context
  const helpTopic = { ai: 11, voice: 11, import: 15, youtube: 15, batch: 6 }[dialog] ?? screen
  const question =
    {
      ai: 'Nạp tệp .env thế nào?',
      voice: 'Nạp tệp .env thế nào?',
      youtube: 'Cách thêm YouTube?',
      import: 'Cần phụ đề nào để thêm phim?',
      batch: tips[6],
    }[dialog] || tips[screen]
  const section = guideLabel(language, screen === 7 ? 'Ôn câu đã lưu' : manual[screen][0])
  function currentContext() {
    // Re-read only approved UI flags at the moment user sends a message.
    const focus = guideFocus(document, screen)
    return {
      ...getLearningState?.(sharePlan),
      sharePlan,
      screen,
      dialog,
      phase: focus.id,
      routineStep: focus.routine,
      geminiConfigured: Boolean(settings.key && settings.provider === 'gemini' && settings.confirmed),
    }
  }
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
          content: ui('Mình đã chặn tin nhắn có vẻ chứa thông tin xác thực. Đừng gửi key hoặc mật khẩu trong trợ lý.'),
        },
      ])
      return
    }
    const rawContext = currentContext()
    const state = safeGuideContext(rawContext, language)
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
          rawContext,
          language,
          log.filter((t) => t.online),
          q,
          controller.signal,
        )
    } catch (err) {
      local = true
      note = language === 'vi' && err.message?.includes('giây') ? err.message : ui('Trợ lý AI tạm thời không phản hồi.')
    } finally {
      clearTimeout(timer)
    }
    if (request.current !== controller) return
    request.current = null
    if (!answer) answer = guideAdvice(q, helpTopic, state, language)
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
            <strong>{section}</strong> · {guideLabel(language, step)}
          </div>
          <div className="guideLog" ref={bottom} aria-live="polite">
            {!log.length && <div className="guideIntro">
              <b>{ui('Bước gợi ý')}</b>
              <p>{recommendGuideStep(safeGuideContext(currentContext(), language), language)}</p>
              <button className="keyLink" type="button" onClick={() => ask(ui('Tôi nên học gì tiếp?'))}>
                {ui('Tôi nên học gì tiếp?')}
              </button>
            </div>}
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
              {guideLabel(language, label)}
            </button>
            <button disabled={busy} onClick={() => ask(ui(question))}>
              <HelpCircle size={15} />
              {ui(question)}
            </button>
          </div>
          <div className="guideNote">
            {online ? (
              <>
                {ui('Khi gửi, Groq nhận câu hỏi, tối đa 4 tin nhắn gần nhất và trạng thái thao tác. Không tự gửi bản ghi hay nội dung bài riêng.')}
                <label className="guideProgressConsent">
                  <input type="checkbox" checked={sharePlan} onChange={(e) => setSharePlan(e.target.checked)} />
                  {ui('Dùng thống kê học và lịch ôn để cá nhân hóa')}
                </label>
              </>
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
