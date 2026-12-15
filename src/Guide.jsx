import { useUiLanguage, useUiText } from './UiLanguage.jsx'
import React, { useState, useEffect, useEffectEvent, useLayoutEffect, useMemo, useRef } from 'react'
import { createPortal } from 'react-dom'
import { Bot, Send, X, Trash2, LocateFixed, HelpCircle } from 'lucide-react'
import { manual, guideAdvice, askGuide, containsKey } from './guide'
import { guideStudioDraft, guideUsesCurrentContext } from './guideStudio.js'
import { speakingHelp } from './guideStudy.js'
import { guideFocus, guideLabel, safeGuideContext, recommendGuideStep } from './guideContext.js'
import './guide.css'

const tips = [
  'Luyện từng từ thế nào?',
  'Tôi muốn tự chọn tình huống.',
  'Chuỗi ngày tính thế nào?',
  'Cách luyện một cụm từ?',
  'Làm sao ôn lại lỗi sai?',
  'Cách tập theo mô tả công việc?',
  'Nhập nhiều tập phim cùng lúc thế nào?',
  'Khi nào cần ôn lại?',
  'Làm sao so giọng mình với mẫu?',
  'Cách học thẻ theo hai chiều?',
  'Luyện nghe qua bài hát thế nào?',
  'Buổi 5 phút có những bước nào?',
  'Bài luyện nâng cao có gì?',
]
const planKey = 'speakly-guide-share-plan'
function allowsProgress() {
  try {
    return window.localStorage.getItem(planKey) === 'on'
  } catch {
    return false
  }
}

function sectionLoading(dialog) {
  const scope = dialog ? 'dialog' : '#main-content'
  return Boolean(document.querySelector(scope + ' [data-section-loading]'))
}

// Keep local exercise identity out of the API context (including private packs).
function focusSnapshot(screen, dialog) {
  return {
    ...guideFocus(document, screen),
    loading: sectionLoading(dialog),
    exercise: document.querySelector('main [data-guide-key]')?.getAttribute('data-guide-key'),
  }
}

export function Guide({ screen, settings, dialog, open, getLearningState, viewKey, sourceVersion, openStudio, studioBlocked }) {
  const ui = useUiText()
  const language = useUiLanguage()
  const [sharePlan, setShare] = useState(allowsProgress)
  const [active, toggle] = useState(false),
    [text, type] = useState(''),
    [log, append] = useState([]),
    [busy, wait] = useState(false)
  const [context, describe] = useState(() => focusSnapshot(screen, dialog))
  const [host, setHost] = useState(null)
  const [anchor, setAnchor] = useState(null)
  const currentDialog = useRef(dialog)
  const toggleButton = useRef(null)
  const chatInput = useRef(null)
  const restoreToggle = useRef(false)
  const request = useRef(),
    bottom = useRef()
  const latestContext = useRef(null)
  const sharing = useRef(sharePlan)
  const declinedLocally = useRef(false)

  function cancelRequest() {
    const pending = request.current
    request.current = null
    if (!pending) return
    pending.controller.abort()
    append((old) => old.filter((item) => item !== pending.message))
    wait(false)
  }
  function applyConsent(value) {
    if (sharing.current === value) return
    sharing.current = value
    // Old replies may quote the learner's progress, even in another tab.
    if (!value) clear()
    setShare(value)
  }
  function setSharePlan(value) {
    declinedLocally.current = !value
    try {
      window.localStorage.setItem(planKey, value ? 'on' : 'off')
      declinedLocally.current = false
      applyConsent(value && allowsProgress())
    } catch {
      declinedLocally.current = true
      applyConsent(false)
    }
  }
  useEffect(() => {
    function sync(event) {
      if (event.type === 'storage') {
        if (event.key !== planKey && event.key !== null) return
        // A later opt-in must not keep progress history from before revocation.
        if (event.key === null || event.newValue !== 'on') return applyConsent(false)
      }
      applyConsent(!declinedLocally.current && allowsProgress())
    }
    window.addEventListener('storage', sync)
    window.addEventListener('pageshow', sync)
    return () => {
      window.removeEventListener('storage', sync)
      window.removeEventListener('pageshow', sync)
    }
  }, [])
  const online = !!settings.groqConfirmed
  // A floating button can land on the speed picker, Next, or even Show key.
  // On phones move the same trigger into the current toolbar, not the panel.
  useLayoutEffect(() => {
    const mobile = matchMedia('(max-width: 700px), (max-width: 1000px) and (max-height: 500px)')
    const compact = matchMedia('(max-width: 400px)')
    const modal = dialog ? document.querySelector('dialog') : null
    if (mobile.matches && currentDialog.current !== dialog) {
      // A phone-sized Guide panel would cover the new dialog's controls.
      // Keep the conversation, but let the dialog take focus and open on its own.
      restoreToggle.current = false
      toggle(false)
    }
    currentDialog.current = dialog
    setHost(modal)
    const place = () => {
      const toolbar = modal || document.querySelector('header')
      const compactAnchor = compact.matches && toolbar?.querySelector('.guideAnchorCompact')
      setAnchor(mobile.matches
        ? compactAnchor || toolbar?.querySelector('.guideAnchor:not(.guideAnchorCompact)')
        : null)
    }
    place()
    mobile.addEventListener('change', place)
    compact.addEventListener('change', place)
    return () => {
      mobile.removeEventListener('change', place)
      compact.removeEventListener('change', place)
    }
  }, [dialog, screen])
  // Some keyboards resize only the visual viewport; ignore pinch zoom.
  // Track that viewport only while the floating composer is open.
  useLayoutEffect(() => {
    const viewport = window.visualViewport
    if (!active || !viewport) return
    const style = document.documentElement.style
    function clear() {
      style.removeProperty('--visible-height')
      style.removeProperty('--keyboard-inset')
    }
    function sync() {
      if (viewport.scale !== 1) return clear()
      const inset = Math.max(0, innerHeight - viewport.height - viewport.offsetTop)
      style.setProperty('--visible-height', viewport.height + 'px')
      style.setProperty('--keyboard-inset', inset + 'px')
    }
    sync()
    window.addEventListener('resize', sync)
    viewport.addEventListener('resize', sync)
    viewport.addEventListener('scroll', sync)
    return () => {
      window.removeEventListener('resize', sync)
      viewport.removeEventListener('resize', sync)
      viewport.removeEventListener('scroll', sync)
      clear()
    }
  }, [active])
  useLayoutEffect(() => {
    const current = () => {
      const next = focusSnapshot(screen, dialog)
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
      attributeFilter: ['class', 'data-guide-step', 'data-guide-key', 'data-interview-action', 'hidden', 'inert', 'disabled', 'open'],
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
  // Invalidate synchronously at commit, not one effect/frame after navigation.
  useLayoutEffect(() => {
    latestContext.current = currentContext
    const pending = request.current
    if (pending && pending.signature !== signature()) cancelRequest()
  })
  useLayoutEffect(() => {
    cancelRequest()
  }, [settings, viewKey, sourceVersion, dialog, language, screen, context.id, context.routine, context.exercise])
  useLayoutEffect(() => () => request.current?.controller.abort(), [])
  const { name: step, selector, label, loading } = context
  const [deferred, defer] = useState(null)
  const scope = useMemo(() => ({}), [active, settings, viewKey, sourceVersion, dialog, language, screen, sharePlan])
  const waitingHere = deferred === scope
  useLayoutEffect(() => defer(null), [scope])
  const sendWhenReady = useEffectEvent(() => {
    if (!waitingHere || loading || sectionLoading(dialog)) return
    defer(null)
    ask(text)
  })
  useEffect(() => {
    if (waitingHere && !loading) sendWhenReady()
  }, [waitingHere, loading])
  const helpTopic = { ai: 11, voice: 11, import: 15, youtube: 15, batch: 6, ipa: 17, studio: 16 }[dialog] ?? (screen === 11 ? 0 : screen === 12 ? 18 : screen)
  const question =
    {
      ai: 'Nạp tệp khóa thế nào?',
      voice: 'Nạp tệp khóa thế nào?',
      youtube: 'Cách thêm YouTube?',
      import: 'Cần phụ đề nào để thêm phim?',
      batch: tips[6],
      ipa: 'Luyện phát âm IPA thế nào?',
      studio: 'Tạo bài luyện với AI thế nào?',
    }[dialog] || tips[screen] || tips[0]
  const section = guideLabel(language, screen === 7 ? 'Ôn câu đã lưu' : screen === 11 ? 'Buổi 5 phút' : screen === 12 ? 'Nâng cao' : manual[screen][0])
  function currentContext(share = sharePlan) {
    // Re-read only approved UI flags at the moment user sends a message.
    const focus = guideFocus(document, screen)
    return {
      ...getLearningState?.(share),
      sharePlan: share,
      hasControl: !!focus.selector,
      screen,
      dialog,
      phase: focus.id,
      routineStep: focus.routine,
      geminiConfigured: Boolean(settings.key && settings.provider === 'gemini' && settings.confirmed),
    }
  }
  function signature() {
    const current = latestContext.current(sharing.current)
    const exercise = document.querySelector('main [data-guide-key]')?.getAttribute('data-guide-key')
    return JSON.stringify([exercise, safeGuideContext(current, language)])
  }
  function closePanel() {
    cancelRequest()
    defer(null)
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
    cancelRequest()
    defer(null)
    append([])
    type('')
    wait(false)
  }
  async function ask(value) {
    const q = value.trim().slice(0, 500)
    if (busy || request.current || !q || sectionLoading(dialog)) return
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
    const studio = openStudio && guideStudioDraft(q)
    if (studio) {
      append(old => [...old.slice(-15), { role: 'user', content: q }, {
        role: 'assistant', studio,
        content: ui('Mình đã soạn yêu cầu. Mở bản nháp để kiểm tra rồi bấm tạo.'),
      }])
      type('')
      return
    }
    const contextual = guideUsesCurrentContext(q)
    const share = sharing.current && allowsProgress()
    applyConsent(share)
    const rawContext = contextual ? currentContext(share) : undefined
    const state = contextual ? safeGuideContext(rawContext, language) : {
      ai: { geminiConfigured: Boolean(settings.key && settings.provider === 'gemini' && settings.confirmed) },
    }
    const direct = speakingHelp(q, language, screen)
    const message = { role: 'user', content: q, section, online: online && !direct, shared: contextual && share, contextual }
    const controller = new AbortController()
    request.current = { controller, message, signature: signature() }
    append((old) => [...old.slice(-15), message])
    type('')
    wait(true)
    let answer, note = ''
    if (online && !direct) {
      // Aborting the network request alone cannot guarantee a reply when the
      // transport (or response body) stalls. Also settle the pending UI turn.
      const { signal } = controller
      const cancelled = new Promise(resolve => signal.addEventListener('abort', () => resolve(null), { once: true }))
      const timer = setTimeout(() => controller.abort(), 10_000)
      try {
        const history = log.filter((t) => t.online && (share || !t.shared))
        answer = await Promise.race([askGuide(settings, rawContext, language, history, q, signal), cancelled])
      } catch (err) {
        if (language === 'vi' && err?.message?.includes('giây')) note = err.message
      } finally {
        clearTimeout(timer)
      }
      if (!answer && !note) note = ui('Trợ lý AI tạm thời không phản hồi.')
    }
    if (request.current?.controller !== controller) return
    // A storage change or a step transition may precede its event/observer.
    if (share && !allowsProgress()) return applyConsent(false)
    if (request.current.signature !== signature()) return cancelRequest()
    request.current = null
    const local = !answer
    if (local) answer = direct || guideAdvice(q, contextual ? helpTopic : undefined, state, language, { providerFailed: online })
    append((old) => [...old, { role: 'assistant', content: answer, local, note, online: !local, shared: contextual && share, contextual }])
    wait(false)
  }
  const launcher = (
    <button
      ref={toggleButton}
      hidden={active}
      className="guideToggle"
      aria-label={ui(anchor ? "Trợ lý ảo Speakly" : "Trợ lý Speakly")}
      aria-expanded={active}
      aria-controls="speakly-guide-panel"
      onClick={() => toggle(true)}
    >
      <Bot size={23} aria-hidden="true" />
      <span>{ui(anchor ? "Trợ lý ảo" : "Trợ lý")}</span>
    </button>
  )
  const widget = (
    <div className={'guide ' + (host ? 'guideModal' : '')}>
      {anchor ? createPortal(launcher, anchor) : launcher}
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
            <button aria-label={ui("Xóa cuộc trò chuyện")} onClick={clear}>
              <Trash2 size={17} />
            </button>
            <button aria-label={ui("Đóng trợ lý")} onClick={closePanel}>
              <X size={20} />
            </button>
          </div>
          <div className="guideState">
            <strong>{section}</strong> · {loading
              ? <span role="status">{ui('Đang tải…')}</span>
              : guideLabel(language, step)}
          </div>
          <div className="guideLog" ref={bottom} aria-live="polite">
            {!loading && !log.length && <div className="guideIntro">
              <b>{ui('Bước gợi ý')}</b>
              <p>{recommendGuideStep(safeGuideContext(currentContext(), language), language)}</p>
              <button className="keyLink" type="button" onClick={() => ask(ui('Tôi nên học gì tiếp?'))}>
                {ui('Tôi nên học gì tiếp?')}
              </button>
              {screen === 0 && !host && (
                <p className="guideKeys">{ui('Phím tắt: Space nghe/dừng · R ghi/dừng · ← → đổi câu · S lưu · Esc đóng hộp thoại.')}</p>
              )}
            </div>}
            {log.map((m, i) => (
              <div key={i} className={'guideLine ' + m.role}>
                {m.content}
                {m.studio && <button className="bordered guideCreate" type="button" disabled={studioBlocked} onClick={() => {
                  if (studioBlocked) return
                  cancelRequest()
                  toggle(false)
                  openStudio(m.studio)
                }}>{ui('Mở bản nháp bài luyện')}</button>}
                {m.studio && studioBlocked && <small>{ui('Dừng hoặc hủy ghi âm trước khi mở công cụ tạo bài.')}</small>}
                {m.note && <small>{m.note}</small>}
                {m.local && <small>{ui("Sổ tay trên máy")}</small>}
              </div>
            ))}
            {busy && <small>{ui("Đang trả lời…")}</small>}
          </div>
          <div className="guideActions">
            {!loading && selector && <button onClick={point}>
              <LocateFixed size={15} />
              {guideLabel(language, label)}
            </button>}
            <button disabled={busy || waitingHere || loading} onClick={() => ask(ui(question))}>
              <HelpCircle size={15} />
              {ui(question)}
            </button>
          </div>
          <div className="guideNote">
            {online ? (
              <>
                {ui('Khi gửi, Groq nhận câu hỏi và tối đa 4 tin nhắn liên quan. Chỉ gửi trạng thái khi câu hỏi cần đến. Không tự gửi bản ghi hay nội dung bài riêng.')}
                <label className="guideProgressConsent">
                  <input type="checkbox" checked={sharePlan} onChange={(e) => setSharePlan(e.target.checked)} />
                  {ui('Dùng thống kê học và lịch ôn để cá nhân hóa')}
                </label>
              </>
            ) : (
              <>
                {ui("Khi chưa có AI, mình có thể hướng dẫn cách dùng Speakly và soạn bản nháp yêu cầu tạo bài.")}{' '}
                {!host && (
                  <button
                    onClick={() => {
                      closePanel()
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
              if (waitingHere || busy || request.current || !text.trim()) return
              // Await the first real exercise snapshot; a placeholder is not
              // a different step. The draft stays in the input until sent.
              if (loading || sectionLoading(dialog)) defer(scope)
              else ask(text)
            }}
          >
            <input
              ref={chatInput}
              aria-label={ui("Hỏi trợ lý")}
              autoComplete="off"
              placeholder={ui("Bạn cần giúp gì?")}
              value={text}
              maxLength={500}
              onChange={(e) => { defer(null); type(e.target.value) }}
            />
            <button aria-label={ui("Gửi câu hỏi")} disabled={busy || waitingHere || !text.trim()}>
              <Send size={18} />
            </button>
          </form>
        </section>
      </div>
    </div>
  )
  return host ? createPortal(widget, host) : widget
}
