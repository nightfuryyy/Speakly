import { compatibleReady } from './compatible.js'
import React, { useId, useLayoutEffect, useRef, useState } from 'react'
import { ArrowLeft, BookOpen, LoaderCircle, Play, Save, Sparkles, Trash2 } from 'lucide-react'
import { useUiLanguage, useUiText } from './UiLanguage.jsx'
import { IeltsLevelGuide } from './IeltsLevelGuide.jsx'
import { cefrLabel } from './cefrLabel.js'
import { Select } from './Select.jsx'
import { canUseGroqBackup } from './gemini.js'
import { generateDialogue } from './coach.js'
import { descriptionLimit, dialogueMessage, levels, readDialogue, turnCounts } from './dialogue.js'
import { newTitleId } from './libraryStore'
import './dialogue.css'

const examples = [
  ['Phỏng vấn xin việc', 'Tôi ứng tuyển vị trí chăm sóc khách hàng. Hãy hỏi tôi về một lần xử lý khiếu nại và kết quả.'],
  ['Trao đổi với đồng nghiệp', 'Tôi cần dời cuộc họp chiều nay. Tôi và đồng nghiệp đều bận, hãy cùng tìm giờ khác và chốt lịch.'],
]

// One local record per script: never replace another tab's work, export the
// original request, or mix private text into synced lesson progress.
const prefix = 'speakly-dialogue-v1-'
function loadSaved() {
  try {
    return Object.keys(localStorage).filter(key => key.startsWith(prefix)).sort().reverse().flatMap(id => {
      try {
        const data = JSON.parse(localStorage.getItem(id))
        return [{ id, dialogue: readDialogue(data, data.level, data.turns.length) }]
      } catch {
        return [] // A damaged record must not hide other lessons or block practice.
      }
    })
  } catch {
    return []
  }
}

function Transcript({ dialogue }) {
  const ui = useUiText()
  return (
    <ol className="dialogueScript">
      {dialogue.turns.map(({ en, vi, answer, answerVi }, i) => (
        <li key={i}>
          <div>
            <strong>{dialogue.role}</strong>
            <p lang="en">{en}</p><p lang="vi">{vi}</p>
          </div>
          <div>
            <strong>{ui('Bạn · {role}', { role: dialogue.learner })}</strong>
            <p lang="en">{answer}</p><p lang="vi">{answerVi}</p>
          </div>
        </li>
      ))}
    </ol>
  )
}

export function DialogueLibrary({ initialView, settings, open, onStart, onExit, draft }) {
  const ui = useUiText()
  const language = useUiLanguage()
  const [description, describe] = useState(draft?.topic || '')
  const levelGuide = useId()
  const [level, setLevel] = useState(draft?.level || 'B1')
  const [size, setSize] = useState(draft?.size || 4)
  const [view, setView] = useState(initialView)
  const [saved, setSaved] = useState(loadSaved)
  const [preview, setPreview] = useState(null)
  const [notice, setNotice] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const request = useRef(null)
  const heading = useRef(null)
  const custom = compatibleReady(settings)
  const ready = custom || (settings.provider === 'gemini' && settings.confirmed && settings.key)
  const backup = canUseGroqBackup(settings)
  const library = view === 'saved'
  const lesson = preview?.dialogue

  useLayoutEffect(() => {
    heading.current.focus({ preventScroll: true })
    window.scrollTo(0, 0)
  }, [view, preview])
  useLayoutEffect(() => {
    setBusy(false)
    return () => {
      const pending = request.current
      request.current = null
      pending?.abort()
    }
  }, [settings, language])

  function cancel() {
    request.current?.abort()
    request.current = null
    setBusy(false)
  }
  function switchView(next) {
    cancel()
    setNotice('')
    setError('')
    setView(next)
    if (next === 'saved') setSaved(loadSaved())
  }
  async function generate() {
    if (!ready || request.current || !description.trim()) return
    const controller = new AbortController()
    request.current = controller
    setBusy(true)
    setError('')
    try {
      const result = await generateDialogue(settings, { description, level, size, language }, controller)
      if (request.current === controller && !controller.signal.aborted) setPreview(result)
    } catch (err) {
      if (request.current === controller) setError(err)
    } finally {
      if (request.current === controller) {
        request.current = null
        setBusy(false)
      }
    }
  }
  function save() {
    try {
      const key = prefix + Date.now() + '-' + newTitleId()
      localStorage.setItem(key, JSON.stringify(lesson))
      setPreview(null)
      describe('')
      switchView('saved')
      setNotice('Đã lưu hội thoại trên trình duyệt này.')
    } catch {
      setError('Chưa lưu được. Hãy kiểm tra bộ nhớ trình duyệt hoặc luyện không lưu.')
    }
  }
  function remove(id, title) {
    if (!window.confirm(ui('Xóa bản lưu “{title}”?', { title }))) return
    try {
      localStorage.removeItem(id)
      switchView('saved')
    } catch {
      setError('Không thể xóa hội thoại trên trình duyệt này.')
    }
  }

  const title = library ? 'Hội thoại của tôi' : preview ? 'Xem trước hội thoại' : 'Tạo hội thoại với AI'
  return (
    <section className="card roleplay dialogueStudio" aria-label={ui(title)}>
      <div className="roleplayHeading">
        <button type="button" onClick={onExit}><ArrowLeft /> {ui('Hội thoại theo chủ đề')}</button>
        <button type="button" onClick={() => switchView(library ? 'create' : 'saved')}>
          {library ? <Sparkles /> : <BookOpen />}
          {ui(library ? preview ? 'Xem trước hội thoại' : 'Tạo hội thoại với AI' : 'Hội thoại của tôi')}
        </button>
      </div>
      <h2 tabIndex={-1} ref={heading}>{ui(title)}</h2>
      {notice && <p role="status">{ui(notice)}</p>}
      {library ? (
        <>
          <p className="roleplayNote">{ui(saved.length
            ? 'Các bài này chỉ được lưu trên trình duyệt hiện tại. Bạn có thể luyện lại mà không cần AI.'
            : 'Chưa có bài nào. Chọn “Tạo hội thoại với AI” để soạn bài đầu tiên.')}</p>
          {saved.map(({ id, dialogue }) => (
            <article key={id} className="savedDialogue">
              <div className="roleplayHeading">
                <div>
                  <h3>{dialogue.title}</h3>
                  <p>{cefrLabel(dialogue.level)} · {ui('{count} lượt hội thoại', { count: dialogue.turns.length })}</p>
                </div>
                <div className="dialogueButtons">
                  <button className="primary" onClick={() => onStart(dialogue, true)}>
                    <Play /> {ui('Luyện ngay')}
                  </button>
                  <button className="bordered" aria-label={ui('Xóa {title}', dialogue)}
                    onClick={() => remove(id, dialogue.title)}><Trash2 /></button>
                </div>
              </div>
              <details>
                <summary>{ui('Xem lời thoại song ngữ')}</summary>
                <Transcript dialogue={dialogue} />
              </details>
            </article>
          ))}
        </>
      ) : preview ? (
        <>
          <p className="roleplayNote">{level} · {preview.provider} · {preview.model}</p>
          <h3>{lesson.title}</h3>
          <p>{lesson.goal}</p>
          <Transcript dialogue={lesson} />
          <p className="roleplayNote">{ui('Hãy kiểm tra lời thoại và bản dịch trước khi lưu. Bài chỉ được lưu trên trình duyệt này.')}</p>
          <div className="roleplayActions">
            <button className="bordered" onClick={() => { setPreview(null); setError('') }}>
              <ArrowLeft /> {ui('Sửa yêu cầu')}
            </button>
            <button className="bordered" onClick={() => onStart(lesson, false)}>{ui('Luyện ngay (không lưu)')}</button>
            <button className="primary" onClick={save}><Save /> {ui('Lưu hội thoại')}</button>
          </div>
        </>
      ) : (
        <>
          <label className="dialogueInput">
            {ui('Bạn muốn luyện tình huống nào?')}
            <textarea rows={4} maxLength={descriptionLimit} disabled={busy} value={description}
              placeholder={ui('Mô tả bối cảnh, vai của bạn và điều bạn muốn nói…')}
              onChange={event => { describe(event.target.value); setError('') }} />
          </label>
          <div className="dialogueButtons">
            {examples.map(([name, text]) => (
              <button type="button" key={name} disabled={busy}
                onClick={() => { describe(ui(text)); setError('') }}>{ui(name)}</button>
            ))}
          </div>
          <div className="dialogueOptions">
            <label className="roleplayTurnCount dialogueLevel">
              {ui('Trình độ')}
              <Select aria-describedby={levelGuide} disabled={busy} value={level} onChange={event => setLevel(event.target.value)}>
                {Object.keys(levels).map(value => <option key={value} value={value}>{cefrLabel(value)}</option>)}
              </Select>
            </label>
            <label className="roleplayTurnCount">
              {ui('Số lượt')}
              <Select disabled={busy} value={size} onChange={event => setSize(Number(event.target.value))}>
                {turnCounts.map(value => <option key={value}>{value}</option>)}
              </Select>
            </label>
          </div>
          <IeltsLevelGuide id={levelGuide} />
          <p className="roleplayNote">{ui('Mỗi lượt có lời của người đối thoại, câu trả lời mẫu và bản dịch tiếng Việt.')}</p>
          <p className="roleplayNote">
            {ui(custom ? 'Khi bạn bấm tạo, API riêng nhận mô tả và lựa chọn của bạn. Chỉ gửi văn bản.' : backup
              ? 'Khi bạn bấm tạo, Gemini nhận mô tả và lựa chọn của bạn. Groq có thể nhận cùng văn bản nếu Gemini không khả dụng.'
              : 'Khi bạn bấm tạo, Gemini nhận mô tả và lựa chọn của bạn.')}
            {' '}{ui('Không nhập khóa API hoặc thông tin riêng tư.')}
          </p>
          <div className="roleplayActions">
            {busy ? (
              <>
                <span role="status"><LoaderCircle className="spin" /> {ui('Đang tạo hội thoại…')}</span>
                <button className="bordered" onClick={cancel}>{ui('Hủy')}</button>
              </>
            ) : ready ? (
              <button className="primary" disabled={!description.trim()} onClick={generate}>
                <Sparkles /> {ui(custom ? 'Tạo với API riêng' : backup ? 'Tạo với Gemini hoặc Groq' : 'Tạo với Gemini')}
              </button>
            ) : (
              <button className="primary" aria-haspopup="dialog" onClick={() => open('ai')}>
                {ui('Cài đặt Gemini để tạo hội thoại')}
              </button>
            )}
          </div>
        </>
      )}
      {error && <p className="error" role="alert">{dialogueMessage(ui, error)}</p>}
    </section>
  )
}
