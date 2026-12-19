import React, { useEffect, useId, useRef, useState, useSyncExternalStore } from 'react'
import { ChevronDown, ChevronUp, Play, SlidersHorizontal } from 'lucide-react'
import { useUiText } from './UiLanguage.jsx'
import './speakingHome.css'

const hintsKey = 'speakly-ui-hints'
function readHints() {
  try { return JSON.parse(localStorage.getItem(hintsKey)) || {} } catch { return {} }
}

// The desktop toolbar already fits in one line. On mobile the practice, not
// lesson creation, is the first task. Use one mounted set of dialog openers so
// the browser can restore focus to the button that launched a tool.
const compactActions = () => window.matchMedia('(max-width: 900px)')
const isCompact = () => compactActions().matches
function watchCompact(notify) {
  const query = compactActions()
  query.addEventListener('change', notify)
  return () => query.removeEventListener('change', notify)
}

export function SpeakingActions({ topic, studio, youtube, saved, micInUse }) {
  const ui = useUiText()
  const compact = useSyncExternalStore(watchCompact, isCompact, () => false)
  const [expanded, setExpanded] = useState(false)
  const trigger = useRef(null)
  const id = useId()
  // Keep Stop in the same place while capturing. Tools can still be opened
  // explicitly during a take to see why Studio is unavailable.
  useEffect(() => { if (micInUse) setExpanded(false) }, [micInUse])
  if (!compact) return <div className="speakingActions">{studio}{topic}{youtube}{saved}</div>
  return (
    <div className="speakingActions speakingActionsCompact" onKeyDown={event => {
      if (event.key !== 'Escape' || !expanded) return
      event.preventDefault()
      setExpanded(false)
      trigger.current?.focus()
    }}>
      {topic}
      <button type="button" className="bordered" ref={trigger} aria-expanded={expanded}
        aria-controls={id} onClick={() => setExpanded(value => !value)}>
        <SlidersHorizontal size={16} aria-hidden="true" /> {ui('Công cụ')}
      </button>
      <div className="speakingToolChoices" id={id} hidden={!expanded}
        role="group" aria-label={ui('Công cụ luyện nói')}>
        {studio}{youtube}{saved}
      </div>
    </div>
  )
}

export function SpeakingSteps({ step, completed }) {
  const ui = useUiText()
  const id = useId()
  // Preserve the guide until the learner finishes the current exercise.
  // A fresh exercise starts compact after the first successful recording.
  const [collapsed, setCollapsed] = useState(() => completed && readHints().speakingStepsCollapsed !== false)
  const label = ui(collapsed ? 'Mở hướng dẫn luyện nói' : 'Thu gọn hướng dẫn luyện nói')
  function toggle() {
    setCollapsed(!collapsed)
    try {
      localStorage.setItem(hintsKey, JSON.stringify({ ...readHints(), speakingStepsCollapsed: !collapsed }))
    } catch { /* Still usable without browser storage. */ }
  }
  return (
    <div className="speakingWalkthrough">
      <ol id={id} className="speakingSteps" data-collapsed={collapsed} aria-label={ui('Các bước luyện nói')}>
        {['Nghe mẫu', 'Nói theo', 'Nghe lại'].map((text, i) => (
          <li key={text} aria-current={step === i ? 'step' : undefined}>
            <span aria-hidden="true">{i + 1}</span>
            {collapsed ? <b className="srOnly">{ui(text)}</b> : ui(text)}
          </li>
        ))}
      </ol>
      {completed && (
        <button type="button" title={label} aria-label={label} aria-controls={id}
          aria-expanded={!collapsed} onClick={toggle}>
          {collapsed ? '?' : <ChevronUp />}
        </button>
      )}
    </div>
  )
}

function DueMenu({ items, count }) {
  const ui = useUiText()
  const id = useId()
  const trigger = useRef()
  const wrap = useRef()
  const [expanded, setExpanded] = useState(false)
  useEffect(() => {
    if (!expanded) return
    const dismiss = event => {
      if (!wrap.current?.contains(event.target)) setExpanded(false)
    }
    document.addEventListener('pointerdown', dismiss)
    document.addEventListener('focusin', dismiss)
    return () => {
      document.removeEventListener('pointerdown', dismiss)
      document.removeEventListener('focusin', dismiss)
    }
  }, [expanded])
  const title = ui('{count} mục cần ôn', { count })
  return (
    <div ref={wrap} className="resumeDue" onKeyDown={e => {
      if (expanded && e.key === 'Escape') {
        e.preventDefault()
        setExpanded(false)
        trigger.current.focus()
      }
    }}>
      <button ref={trigger} type="button" aria-expanded={expanded} aria-controls={id}
        aria-label={title} title={title} onClick={() => setExpanded(!expanded)}>
        <b aria-hidden="true">{count}</b>
        <span>{title}</span>
        <ChevronDown />
      </button>
      <ul hidden={!expanded} id={id} aria-label={ui('Đến hạn')}>
        {items.map(([label, open]) => (
          <li key={label}><button type="button" onClick={open}>{label}</button></li>
        ))}
      </ul>
    </div>
  )
}

export function ResumeBar({ active, onRoutine, dueItems, dueCount, topic, index, tomorrow }) {
  const ui = useUiText()
  const due = dueItems.length > 0
  const kind = active ? 'routine' : due ? 'due' : 'position'
  const position = ui('{topic} · Câu {line}/{total}', {
    topic: ui(topic.name), line: index + 1, total: topic.lines.length,
  })
  const next = !due && tomorrow.filter(Boolean).join(' · ')
  return (
    <div data-resume-bar="" data-kind={kind}>
      {active ? (
        <button className="resumeSession" type="button" onClick={onRoutine}>
          <Play fill="currentColor" />
          {ui('Tiếp tục buổi 5 phút · Bước {step}/4', { step: active.step + 1 })}
        </button>
      ) : (
        <span className="resumePosition" title={position}>
          <strong>{ui('Tiếp tục:')} </strong>{position}
        </span>
      )}
      {next && <small title={next}>{ui('Ngày mai:')} {next}</small>}
      {due ? <DueMenu items={dueItems} count={dueCount} /> : !active && (
        <button type="button" onClick={onRoutine}><Play fill="currentColor" /> {ui('Luyện 5 phút')}</button>
      )}
    </div>
  )
}

// Reuse the mounted controls so disabled buttons and the final sentence use
// exactly the same rules as a click. Recording can also begin a replacement.
export function useSpeakingShortcuts(enabled, toggleRecording) {
  const sample = useRef(null)
  const previous = useRef(null)
  const next = useRef(null)
  const save = useRef(null)
  const onKeyDown = React.useEffectEvent(event => {
    if (event.defaultPrevented || event.isComposing || event.altKey || event.ctrlKey || event.metaKey ||
      !window.matchMedia('(min-width: 901px) and (pointer: fine)').matches) return
    const target = event.target
    if (target.isContentEditable ||
      target.closest?.('input, textarea, select, [role="textbox"], [role="dialog"], dialog, #speakly-guide-panel') ||
      document.querySelector('dialog[open], [aria-modal="true"]:not([hidden])')) return
    // Space must still activate a focused button/link when tabbing.
    if (event.key === ' ' && target.closest?.('button, summary, a, [role="button"]')) return
    const key = event.key.toLowerCase()
    const control = { ' ': sample, s: save, arrowleft: previous, arrowright: next }[key]
    if (!control && key !== 'r') return
    event.preventDefault()
    if (event.repeat) return
    if (key === 'r') toggleRecording()
    else control.current?.click()
  })
  useEffect(() => {
    if (!enabled) return
    const listener = event => onKeyDown(event)
    window.addEventListener('keydown', listener)
    return () => window.removeEventListener('keydown', listener)
  }, [enabled])
  return enabled ? { sample, previous, next, save } : null
}
