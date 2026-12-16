import './ieltsLevelGuide.css'
import { author as appAuthor } from '../package.json'
import { cefrLabel, ieltsReference } from './cefrLabel.js'
import { AdvancedPractice } from './AdvancedPractice.jsx'
import { compatibleEndpoint, compatibleKeyMatches, compatiblePresets, compatibleReady, compatibleRequest } from './compatible.js'
import { lazySection } from './lazySection.jsx'
import './ipaPractice.css'
import { applyNewcomerPreview } from './newcomerPreview.js'
import { installErrorReports } from './clientErrors.js'
import { Select, SpeedSelect } from './Select.jsx'
import { saveProgressGroup } from './progress.js'
import { UiLanguagePicker, UiLanguageProvider, useUiText } from './UiLanguage.jsx'
import '@fontsource-variable/geist'
import '@fontsource-variable/geist-mono'
import '@fontsource-variable/newsreader'
import { isValidGroup } from './backup'
import './style.css'
import { recordedTopics, topicAudio } from './topicAudio'
import { LessonTranslation } from './LessonTranslation'
import { MicHelp, FileRecording } from './MicHelp'
import { fileRecording, speechUpload } from './audio'
import { Guide } from './Guide.jsx'
import { Flashcards, useCardCounts } from './Flashcards'
import { CardButton } from './CardButton'
import './dialogue.css'
import { ProgressSync, useProgressSync } from './ProgressSync.jsx'
import { DataBackup } from './DataBackup'
import { BookOpen, CopyPlus } from 'lucide-react'
import { KeySettings } from './KeySettings'
import { nativeKeyMessage, nativeKeyValid } from './nativeKey.js'
import { defaults, isSlot, managedGeminiKeys } from './provider'
import { resetKeyOrder } from './quota'
import { speech, clearVoice } from './voice'
import { transcribe, transcribeWhisper, liveSession } from './transcription'
import { canRetryRecording, recordingBackupKey, recordingMessage, recordingPreference,
  reviewRecording, saveRecordingPreference } from './recordingRetry.js'
import { ResumeBar, SpeakingSteps, useSpeakingShortcuts } from './SpeakingHome'
import { tomorrowCount } from './reviewDates'
import { OfflineFeedback } from './OfflineFeedback'
import { Recognition } from './Recognition'
import { hasDueRoutine, migrateRoutine, readRoutine, routineDay, routinePrompts, routineTomorrow } from './fiveMinuteStore'
import './speakingLibrary.css'
import React, { useState, useRef, useEffect, useEffectEvent, useLayoutEffect } from 'react'
import { createPortal } from 'react-dom'
import { createRoot } from 'react-dom/client'
import {
  AudioLines,
  Clapperboard,
  BriefcaseBusiness,
  LibraryBig,
  Music2,
  Layers,
  Headphones,
  Volume2,
  Bookmark,
  Mic,
  Settings,
  Sparkles,
  MessagesSquare,
  ChevronRight,
  ChevronDown,
  ArrowRight,
  ArrowLeft,
  X,
  Lightbulb,
  Square,
  Pause,
  Play,
  RotateCcw,
  Eye,
  EyeOff,
  Trophy,
  ExternalLink,
  LockKeyhole,
  PencilLine,
  LoaderCircle,
  ChartColumn,
  Flame,
  Info,
  Trash2,
  CircleCheck,
  List,
  MessageCircle,
} from 'lucide-react'
import { Curriculum, SourcePicker, useContent, useCurriculum } from './Curriculum'
import { useLessonPosition } from './lessonPosition'
import { sentenceKey } from './content'
import { Art, HeroArt, backgrounds } from './Art'
import { analyze } from './coach'
import { models, calls, compatibleModels, probeModel, canUseGroqBackup } from './gemini'
import { Review, useReviewSchedule, reviewDueCount } from './Review'
import './songs.css'
import { addTitle, newTitleId } from './libraryStore'
import './cinema.css'
import { dictationBank, mistakeCount } from './dictationReview.js'
import { record } from './audio'
import './dictation.css'
import './workspace.css'
import './reading.css'
import './today.css'

installErrorReports()

// Keep the shell (including native dialogs) interactive while a section loads.
// Some screen styles also apply to shared controls on the speaking page.
const IpaPractice = lazySection(() => import('./IpaPractice.jsx'), 'IpaPractice')
const SoundDrills = lazySection(() => import('./SoundDrills.jsx'), 'SoundDrills')
const WordTraps = lazySection(() => import('./WordTraps.jsx'), 'WordTraps')
const Studio = lazySection(() => import('./StudioSection.jsx'), 'StudioSection')
const Roleplay = lazySection(() => import('./Roleplay.jsx'), 'Roleplay')
const Study = lazySection(() => import('./Study.jsx'), 'Study')
const Interview = lazySection(() => import('./Interview.jsx'), 'Interview')
const Songs = lazySection(() => import('./Songs.jsx'), 'Songs')
const Dictation = lazySection(() => import('./Dictation.jsx'), 'Dictation')
const YouTubeImport = lazySection(() => import('./YouTube.jsx'), 'YouTubeImport')
const loadLibrary = () => import('./Library.jsx')
const Library = lazySection(loadLibrary, 'Library')
const BatchImport = lazySection(loadLibrary, 'BatchImport')
const loadCinema = () => import('./Cinema.jsx')
const Cinema = lazySection(loadCinema, 'Cinema')
const FilmImport = lazySection(loadCinema, 'FilmImport')

const nav = [
  ['Luyện nói', Mic],
  ['Hội thoại', MessagesSquare],
  ['Tiến độ', ChartColumn],
  ['Theo phim', Clapperboard],
  ['Nghe chép', Headphones],
  ['Phỏng vấn', BriefcaseBusiness],
  ['Thư viện', LibraryBig],
  ['Ôn tập', Layers],
  ['Luyện đọc', BookOpen],
  ['Flashcard', CopyPlus],
  ['Bài hát', Music2],
  ['Buổi 5 phút', Mic],
  ['Nâng cao', Layers],
]
const groups = [
  ['Hôm nay', [0,1,5], Mic],
  ['Kho bài', [6,8,3,10,4], LibraryBig],
  ['Ôn tập', [7,9], Layers],
  ['Tiến độ', [2], ChartColumn],
  ['Nâng cao', [12], Trophy],
]
const routes = [
  '',
  '#hoi-thoai',
  '#tien-do',
  '#phim',
  '#nghe-chep',
  '#phong-van',
  '#thu-vien',
  '#on-tap',
  '#luyen-doc',
  '#flashcard',
  '#bai-hat',
  '#nam-phut',
  '#nang-cao',
]
const fiveMinuteScreen = routes.indexOf('#nam-phut')
const advancedScreen = routes.indexOf('#nang-cao')
function scrollToStart() {
  window.scrollTo({ top: 0, left: 0, behavior: 'instant' })
}
function screenFromHash() {
  const { hash } = location
  if (hash.startsWith('#bai-hat/')) return 10
  return ['#tai-lieu', '#kho-bai-noi'].includes(hash)
    ? 8
    : Math.max(0, routes.indexOf(hash))
}
const levels = { A1: 'Cơ bản', A2: 'Sơ cấp', B1: 'Trung cấp', B2: 'Trung cao cấp' }
const wave = [4, 9, 16, 25, 12, 31, 46, 23, 15, 30, 51, 37, 17, 26, 40, 19, 10, 5]
const MicActivity = React.createContext(null)
const studioMicNotice = 'Dừng hoặc hủy ghi âm trước khi mở công cụ tạo bài.'
const initial = { provider: 'gemini', model: models[0], key: '', confirmed: false }
const settingsStorageKey = 'speakly-settings'
const groqOptOut = 'speakly-groq-fallback-off'
const groqRecordingPreference = 'speakly-groq-recorded'
const sameKeys = (a = [], b = []) => a.length === b.length && a.every((key, i) => key === b[i])
function preferences(value) {
  return {
    remember: true,
    model: models.includes(value.model) ? value.model : initial.model,
    geminiVoice: ['Kore', 'Puck', 'Aoede'].includes(value.geminiVoice) ? value.geminiVoice : 'Kore',
    groqVoice: ['hannah', 'troy', 'austin'].includes(value.groqVoice) ? value.groqVoice : 'hannah',
  }
}
function useLocal(name, fallback) {
  const [value, set] = useState(() => {
    try {
      const stored = JSON.parse(localStorage.getItem(name))
      return isValidGroup(name, stored) ? stored : fallback
    } catch {
      return fallback
    }
  })
  const previous = useRef(value)
  useEffect(() => {
    if (previous.current === value) return
    previous.current = value
    try {
      saveProgressGroup(name, value)
    } catch {}
  }, [name, value])
  return [value, set]
}
function day(offset = 0) {
  const d = new Date()
  d.setDate(d.getDate() + offset)
  return [d.getFullYear(), d.getMonth() + 1, d.getDate()].join('-')
}
function streak(days) {
  let count = 0,
    start = days[day()] ? 0 : 1
  while (days[day(-count - start)]) count++
  return count
}
function Dialog({ title, close, children }) {
  const ui = useUiText()
  const ref = useRef()
  useLayoutEffect(() => {
    const el = ref.current
    const opener = document.activeElement
    el.showModal()
    document.body.style.overflow = 'hidden'
    return () => {
      el.close()
      document.body.style.overflow = ''
      if (opener?.isConnected) opener.focus({ preventScroll: true })
    }
  }, [])
  return (
    <dialog
      ref={ref}
      aria-label={title}
      onCancel={(e) => {
        e.preventDefault()
        close()
      }}
      onClick={(e) => {
        if (e.target === ref.current) close()
      }}
    >
      <section>
        <div className="row modalTitle">
          <h2>{title}</h2>
          <button aria-label={ui("Đóng")} className="icon" onClick={close}>
            <X />
          </button>
          <span className="guideAnchor" />
        </div>
        {children}
      </section>
    </dialog>
  )
}
function AISettings({ settings, save, voiceOnly = false }) {
  const ui = useUiText()
  const [keys, manage] = useState(voiceOnly || !!settings.pending)

  const [value, set] = useState(settings)
  useLayoutEffect(() => {
    set(old => ({ ...old, groqRecordingFallback: settings.groqRecordingFallback, recordingChoice: undefined }))
  }, [settings.groqRecordingFallback])
  const drafts = useRef({})
  const [checking, check] = useState(false)
  const [notice, notify] = useState('')
  const probe = useRef()
  useLayoutEffect(() => () => probe.current?.abort(), [])
  async function inspect(test = false) {
    if (value.provider !== 'compatible' && !nativeKeyValid(value.provider, value.key, true)) return
    check(true)
    notify('')
    const controller = new AbortController()
    probe.current = controller
    const timer = setTimeout(() => controller.abort(), test ? 45000 : 15000)
    try {
      if (test) {
        if (value.provider === 'compatible') {
          const { response } = await compatibleRequest(value, 'Reply with Hello.', controller.signal)
          const data = await response.json()
          controller.signal.throwIfAborted()
          if (typeof data?.choices?.[0]?.message?.content !== 'string' || !data.choices[0].message.content.trim())
            throw Error('API không trả về nội dung văn bản.')
          notify(ui('API riêng đã trả lời thành công.'))
          return
        }
        await probeModel(value, controller.signal)
        if (controller.signal.aborted) return
        notify(ui('{model} đã phản hồi yêu cầu văn bản. Hạn mức có thể thay đổi.', { model: value.model }))
        return
      }
      const found = await compatibleModels(value, controller.signal)
      if (controller.signal.aborted) return
      notify(
        found.length
          ? ui('API liệt kê {count} model phù hợp. Danh sách không xác nhận hạn mức còn lại.', { count: found.length })
          : ui('API không liệt kê model phù hợp. Hãy kiểm tra dự án.'),
      )
      set((prev) => ({
        ...prev,
        available: found,
        model: !found.length || found.includes(prev.model) ? prev.model : found[0],
      }))
    } catch (err) {
      if (value.provider === 'compatible') {
        if (probe.current !== controller) return
        const status = err.cause?.status
        const safe = [
          'API không trả về nội dung văn bản.',
          'Không kết nối được API riêng. Kiểm tra HTTPS, mạng và quyền gọi từ trình duyệt (CORS).',
        ].includes(err.message) ? err.message : 'Không kiểm tra được API riêng. Kiểm tra URL, model và key.'
        notify(ui(status === 401 ? 'API key không hợp lệ. Hãy kiểm tra trong Cài đặt AI.'
          : status === 429 ? 'Đã chạm giới hạn AI (429).' : safe))
        return
      }
      notify(
        err instanceof TypeError || controller.signal.aborted
          ? ui('Không kết nối được Google. Thử lại sau.')
          : err.message,
      )
    } finally {
      clearTimeout(timer)
      if (probe.current === controller) check(false)
    }
  }
  const [visible, show] = useState(false)
  const gem = value.provider === 'gemini'
  const custom = value.provider === 'compatible'
  const validNativeKey = !custom && nativeKeyValid(value.provider, value.key, true)
  const slots = managedGeminiKeys()
  const managedGemini = gem && isSlot(value.key)
  const chooseGemini = personal => {
    probe.current?.abort()
    notify('')
    show(false)
    set(old => ({
      ...old, key: personal ? '' : slots[0], spares: personal ? [] : slots.slice(1),
      automatic: !personal, confirmed: !personal, geminiSeparate: false, available: undefined,
      ...(personal && old.voice === 'gemini' ? { voice: 'device' } : {}),
    }))
  }
  const patch = (changes) => set({ ...value, ...changes })
  if (keys)
    return (
      <KeySettings
        settings={value}
        save={(s) => save({ ...s, pending: undefined, remember: value.remember })}
        back={() => manage(false)}
      />
    )
  return (
    <form
      className="settings"
      onSubmit={(e) => {
        e.preventDefault()
        if (
          !checking &&
          value.key.trim() &&
          (!gem || (value.confirmed && value.available?.length !== 0)) &&
          (custom ? compatibleReady(value) : validNativeKey)
        )
          save({ ...value, pending: undefined, key: value.key.trim() })
      }}
    >
      <p className="settingsLead">
        {ui("AI là tùy chọn. Không có key, bạn vẫn nghe mẫu, ghi âm và tự so sánh. Thêm key Gemini miễn phí để nhận góp ý phát âm và cách dùng từ.")}
      </p>
      <div className="switch">
        {['gemini', 'router', 'compatible'].map((p, i) => (
          <button
            key={p}
            type="button"
            className={value.provider === p ? 'selected' : ''}
            aria-pressed={value.provider === p}
            onClick={() => {
              if (p !== value.provider) {
                probe.current?.abort()
                notify('')
                drafts.current[value.provider] = value
                const draft = drafts.current[p] || {
                  ...initial,
                  provider: p,
                  geminiRender: value.geminiRender,
                  automatic: p === 'gemini' && slots.length > 0,
                  ...(p === 'gemini' && slots.length > 0 ? {
                    key: slots[0], spares: slots.slice(1), confirmed: true,
                  } : {}),
                  groq: value.groq,
                  groqConfirmed: value.groqConfirmed,
                  groqFallback: value.groqFallback,
                  groqRecorded: value.groqRecorded,
                  groqRecordingFallback: value.groqRecordingFallback,
                  groqVoice: value.groqVoice,
                  groqSeparate: value.groqSeparate,
                  orpheus: value.orpheus,
                  voice: value.voice === 'groq' ? 'groq' : 'device',
                }
                set({ ...draft, remember: value.remember })
                show(false)
              }
            }}
          >
            {['Gemini', 'OpenRouter Free', 'OpenAI-compatible'][i]}
          </button>
        ))}
      </div>
      {gem && slots.length > 0 && (
        <label>
          {ui('Nguồn key Gemini')}
          <Select value={managedGemini ? 'managed' : 'personal'} disabled={checking}
            onChange={e => chooseGemini(e.target.value === 'personal')}>
            <option value="managed">{ui('Key máy chủ (khuyên dùng)')}</option>
            <option value="personal">{ui('Key Gemini riêng')}</option>
          </Select>
        </label>
      )}
      {gem && !managedGemini && (
        <p className="note">{ui('Key riêng gửi thẳng từ trình duyệt đến Google, không qua Render. Google có thể giới hạn theo vùng hoặc yêu cầu gói phù hợp. Chỉ dùng key riêng được giới hạn quyền; tiện ích trình duyệt và mã của trang có thể truy cập key đang nhập.')}</p>
      )}
      <label>
        {ui("Model")}
        {gem ? (
          <Select
            disabled={checking || value.available?.length === 0}
            value={value.model}
            onChange={(e) => {
              notify('')
              patch({ model: e.target.value })
            }}
          >
            {value.available?.length === 0 && (
              <option value={value.model}>{ui("Không có model phù hợp")}</option>
            )}
            {(value.available || models).map((m) => (
              <option key={m}>{m}</option>
            ))}
          </Select>
        ) : custom ? (
          <input required disabled={checking} maxLength={150} value={value.compatibleModel || ''} placeholder="vendor/model"
            onChange={e => patch({ compatibleModel: e.target.value.trim(), confirmed: false })} />
        ) : (
          <input value="openrouter/free" readOnly />
        )}
      </label>
      {custom && <>
        <label>Base URL
          <input type="url" disabled={checking} required maxLength={250} placeholder="https://openrouter.ai/api/v1"
            value={value.compatibleURL || ''} onChange={e => patch({ compatibleURL: e.target.value, key: '', confirmed: false })} />
        </label>
        <div className="row compatiblePresets" role="group" aria-label={ui('Địa chỉ API thường dùng')}>
          {Object.entries(compatiblePresets).map(([name, base]) => (
            <button type="button" className="keyLink" key={name}
              disabled={checking} aria-pressed={value.compatibleURL === base}
              onClick={() => {
                if (value.compatibleURL !== base) patch({ compatibleURL: base, compatibleModel: '', key: '', confirmed: false })
              }}>{name}</button>
          ))}
        </div>
        {value.key && compatibleEndpoint(value.compatibleURL) && !compatibleKeyMatches(compatibleEndpoint(value.compatibleURL), value.key) &&
          <small role="alert">{ui('Key này không dùng được với địa chỉ đã chọn. Không dán key OpenAI trực tiếp.')}</small>}
        {value.compatibleURL && !compatibleEndpoint(value.compatibleURL) && <small role="alert">{ui('Chọn Base URL HTTPS công khai. Không gửi key OpenAI trực tiếp từ trình duyệt.')}</small>}
        {compatibleEndpoint(value.compatibleURL) && <small>{compatibleEndpoint(value.compatibleURL)}</small>}
        <label className="agree"><input type="checkbox" required disabled={checking} checked={!!value.confirmed}
          onChange={e => patch({ confirmed: e.target.checked })} />
          {ui('Tôi tin cậy địa chỉ này, API cho phép gọi từ trình duyệt (CORS) và tôi đã kiểm tra giá. Chỉ gửi văn bản trực tiếp; không gửi bản ghi hay tự đổi dịch vụ.')}</label>
      </>}
      <p>
        {gem
          ? ui('Gemini nghe bản ghi, góp ý phát âm và sửa cách dùng từ. Khi nhập câu, bạn chỉ nhận góp ý về văn bản.')
          : custom ? ui('Chỉ hỗ trợ tác vụ văn bản.') : ui('OpenRouter chỉ nhận văn bản. Nhập lời bạn nói hoặc dùng micrô trên bàn phím để nhận góp ý về từ vựng và ngữ pháp.')}
      </p>
      <button
        type="button"
        className="keyLink keyOpen"
        disabled={checking}
        onClick={() => manage(true)}
      >
        {ui("Giọng đọc và khóa Gemini, Groq")}
      </button>
      <p className="note">
        <LockKeyhole size={17} />
        {value.automatic && !custom
          ? ui('Tự nạp cấu hình cá nhân khi mở trang. Chỉ sử dụng dự án Free Tier chưa bật thanh toán.')
          : ui('Key bạn nhập chỉ ở trong bộ nhớ đến khi tải lại trang.')}{' '}
        {ui("Khi dùng AI, dữ liệu được gửi tới nhà cung cấp. Tránh chia sẻ thông tin riêng tư. Khi hết hạn mức, Speakly tuân theo thời gian chờ của nhà cung cấp.")}
      </p>
      {isSlot(value.key) ? (
        <div className="note">
          {ui('Gemini: {gemini} key máy chủ.', { gemini: 1 + (value.spares?.length || 0) })}
          {value.groq?.some(isSlot) && ' ' + ui('Groq: {groq} key máy chủ.', { groq: value.groq.filter(isSlot).length })}
          {value.groq?.some(key => !isSlot(key)) && ' ' + ui('Groq: {groq} key riêng (gọi từ trình duyệt).', { groq: value.groq.filter(key => !isSlot(key)).length })}
        </div>
      ) : (
        <div>
          <div className="row">
            <label htmlFor="key">API key</label>
            {!custom && <a
              target="_blank"
              rel="noreferrer"
              href={
                gem ? 'https://aistudio.google.com/app/apikey' : 'https://openrouter.ai/settings/keys'
              }
            >
              {ui("Lấy key")} <ExternalLink size={14} />
            </a>}
          </div>
          <div className="pass">
            <input
              disabled={checking}
              id="key"
              autoComplete="off"
              autoCapitalize="off"
              spellCheck="false"
              type={visible ? 'text' : 'password'}
              placeholder={custom ? "API key" : gem ? ui("Nhập Gemini API key") : ui("Nhập OpenRouter API key")}
              required
              pattern="\S+"
              value={value.key}
              aria-invalid={!custom && !!value.key && !validNativeKey || undefined}
              aria-describedby={!custom && !!value.key && !validNativeKey ? 'native-key-warning' : undefined}
              onChange={(e) => {
                const key = e.target.value.trim()
                if (isSlot(key)) return
                notify('')
                patch({
                  key,
                  confirmed: false,
                  available: undefined,
                  spares: [],
                  geminiSeparate: false,
                })
              }}
            />
            <button
              className="icon"
              type="button"
              aria-label={visible ? ui("Ẩn key") : ui("Hiện key")}
              onClick={() => show(!visible)}
            >
              {visible ? <EyeOff /> : <Eye />}
            </button>
          </div>
        </div>
      )}
      {!custom && !!value.key && !validNativeKey && <small id="native-key-warning" role="alert">{ui(nativeKeyMessage)}</small>}
      {custom && <div className="modelCheck">
        <button type="button" className="bordered" disabled={checking || !compatibleReady(value)}
          onClick={() => inspect(true)}>{ui('Kiểm tra kết nối')}</button>
        <small>{ui('Gửi một câu mẫu, có thể tốn hạn mức.')}</small>
        {notice && <small role="status">{notice}</small>}
      </div>}
      {gem && !isSlot(value.key) && (
        <label className="agree">
          <input
            type="checkbox"
            checked={value.confirmed}
            required
            onChange={(e) => patch({ confirmed: e.target.checked })}
          />
          <span>
            {ui("Tôi đã kiểm tra key thuộc dự án")}{' '}
            <a href="https://ai.google.dev/gemini-api/docs/pricing" target="_blank" rel="noreferrer">
              Free Tier
            </a>{' '}
            {ui("chưa bật thanh toán. Speakly không kiểm tra được gói của key.")}
          </span>
        </label>
      )}
      <label className="agree">
        <input
          type="checkbox"
          checked={!!value.remember}
          onChange={(e) => patch({ remember: e.target.checked })}
        />
        {ui("Nhớ model và giọng đọc trên thiết bị này (không lưu key)")}
      </label>
      {gem && value.groqConfirmed && (
        <label className="agree">
          <input
            type="checkbox"
            checked={value.groqFallback !== false}
            onChange={(e) => patch({ groqFallback: e.target.checked })}
          />
          {ui('Dùng Groq dự phòng cho văn bản khi Gemini bận hoặc hết lượt. Gửi câu trả lời, bản chép lời và ngữ cảnh nếu có.')}
        </label>
      )}
      {gem && value.groqConfirmed && (
        <label className="agree">
          <input type="checkbox" checked={!value.groqRecorded && !!value.groqRecordingFallback}
            disabled={!!value.groqRecorded}
            onChange={(e) => patch({ groqRecordingFallback: e.target.checked, recordingChoice: e.target.checked })} />
          {ui('Tự chuyển bản ghi sang Groq khi Gemini lỗi. Groq có thể chép lời và nhận xét văn bản kèm ngữ cảnh. Nếu lỗi, hệ thống sẽ thử lại sau ít nhất 5 giây rồi thử Gemini thêm một lần cuối.')}
        </label>
      )}
      {gem && value.groqConfirmed && (
        <label className="agree">
          <input type="checkbox" checked={value.groqRecorded === true}
            onChange={(e) => patch({ groqRecorded: e.target.checked })} />
          {ui('Dùng Groq mặc định khi nhận xét bản ghi. Chỉ gửi âm thanh khi bạn bấm nút chép lời và nhận xét; không chấm phát âm.')}
        </label>
      )}
      {gem && (
        <div className="modelCheck">
          <div className="row">
            <button
              className="bordered"
              type="button"
              disabled={checking || !validNativeKey || !value.confirmed}
              onClick={() => inspect()}
            >
              {checking ? ui("Đang kiểm tra…") : ui("Kiểm tra model")}
            </button>
            <a href="https://aistudio.google.com/docs/rate-limits" target="_blank" rel="noreferrer">
              {ui("Xem hạn mức")} <ExternalLink size={14} />
            </a>
          </div>
          {notice && <small role="status">{notice}</small>}
          {!!value.available?.length && (
            <small>
              <button
                type="button"
                disabled={checking || !validNativeKey || !value.confirmed}
                className="probe"
                onClick={() => inspect(true)}
              >
                {ui("Thử model đã chọn")}
              </button>{' '}
              · {ui("Gửi một câu mẫu, dùng 1 lượt API.")}
            </small>
          )}
          <small>
            {ui('{count} yêu cầu tới model này trong phiên · Không tự chuyển sang model tính phí.', { count: calls(value.model) })}
          </small>
          <small>
            {ui('Khi nhận xét, tạo câu hỏi hoặc hội thoại, nếu model bận hay hết hạn mức riêng, Speakly có thể thử thêm một lần với model Gemini Free Tier khác.')}
          </small>
        </div>
      )}
      <div className="row">
        {(settings.key || settings.groqConfirmed || settings.pending) && (
          <button type="button" className="danger" onClick={() => save(initial)}>
            <Trash2 />
            {settings.automatic ? ui("Tắt AI trong phiên") : ui("Xóa key")}
          </button>
        )}
        <button
          type="submit"
          className="primary"
          disabled={checking || (gem && value.available?.length === 0) || (!custom && !!value.key && !validNativeKey)}
        >
          {ui("Lưu cài đặt")}
        </button>
      </div>
    </form>
  )
}
function TopicList({ active, onSelect, all = false }) {
  const ui = useUiText()
  const { topic: topics } = useContent()
  const ids = all ? topics.map((_, i) => i) : [0, 1, 2, 3, active > 4 ? active : 4]
  return (
    <div className="topicList">
      {ids.map((i) => (
        <button
          key={i}
          className={'topic ' + (i === active ? 'active' : '')}
          aria-pressed={i === active}
          onClick={() => onSelect(i)}
        >
          <Art id={i} />
          <span>
            <strong>{ui(topics[i].name)}</strong>
            <small>
              {cefrLabel(topics[i].level)} <b>•</b> {topics[i].lines.length} {ui("câu")}{i >= recordedTopics ? ' · ' + ui('Mới') : ''}
            </small>
          </span>
          <ChevronRight />
        </button>
      ))}
    </div>
  )
}
function Progress({ stats, onSelect, sync }) {
  const ui = useUiText()
  const { topic: topics } = useContent()
  const total = Object.values(stats.days).reduce((sum, n) => sum + n, 0)
  return (
    <>
      <div className="stats">
        {[
          [Flame, streak(stats.days), 'Ngày liên tiếp'],
          [Mic, total, 'Lượt ghi âm'],
          [CircleCheck, stats.done.length + '/' + topics.reduce((sum, t) => sum + t.lines.length, 0), 'Câu đã luyện'],
        ].map(([Icon, value, label]) => (
          <section key={label} className="card">
            <Icon />
            <div>
              <strong>{value}</strong>
              {ui(label, { count: value })}
            </div>
          </section>
        ))}
      </div>
      <section className="card detail">
        <h2>{ui("Tiến độ theo chủ đề")}</h2>
        <p>
          {ui("Mỗi câu được đánh dấu khi bạn hoàn thành một bản ghi có âm thanh. Lượt ghi âm gồm cả hội thoại và luyện theo phim.")}
        </p>
        {topics.map((t, i) => {
          const n = t.lines.filter((_, j) => stats.done.includes(sentenceKey(t, i, j))).length
          return (
            <button className="progressItem" key={i} onClick={() => onSelect(i)}>
              <Art id={i} />
              <div>
                <div className="row">
                  <strong>{ui(t.name)}</strong>
                  <span>
                    {n}/{t.lines.length} {ui("câu")}
                  </span>
                </div>
                <div className="meter">
                  <div style={{ width: (n / t.lines.length) * 100 + '%' }} />
                </div>
              </div>
              <ChevronRight />
            </button>
          )
        })}
      </section>
      <ProgressSync sync={sync} />
      <DataBackup />
    </>
  )
}
function Wave({ level, right }) {
  return (
    <div className={'wave' + (right ? ' right' : '')} aria-hidden="true">
      {wave.map((v, i) => (
        <i key={i} style={{ height: level == null ? v : Math.min(62, 4 + v * level * 2) }} />
      ))}
    </div>
  )
}
const recordedWords = new Set(__SPEAKLY_WORDS__)
function wordAudio(word) {
  const id = word.toLowerCase().replace(/['’]/g, '')
  return recordedWords.has(id) ? '/audio/words/' + id + '.mp3' : null
}
// The disclosure mounts and unmounts with the actual switch, never on a
// different page or when the learner cannot choose live transcription.
function LiveDisclosure() {
  const ui = useUiText()
  const [target, setTarget] = useState(null)
  useLayoutEffect(() => setTarget(document.getElementById('live-disclosure')), [])
  return target && createPortal(' ' + ui('Khi bật “Nhận diện trực tiếp · Google”, âm thanh được gửi đến Google ngay trong lúc ghi.'), target)
}

function Training({
  homeState,
  completed,
  topic,
  startRole,
  id,
  index,
  chat,
  settings,
  open,
  onRecord,
  onNext,
  onPrev,
  star,
  save,
  listen,
  off,
  playing,
  rate,
  setRate,
  history,
  question,
  previousAnswer,
  onRespond,
}) {
  const ui = useUiText()
  const [heardSample, setHeardSample] = useState(false)
  const [sample, ipa, vi] = topic.lines[index]
  const en = chat ? question.en : sample
  const hint = chat
    ? typeof question.hint === 'number'
      ? topic.lines[question.hint][0]
      : question.hint
    : ''
  const orderLatte = chat && id === 0 && index === 0 && !question.custom
  const length = chat ? topic.questions.length : topic.lines.length
  const last = index === length - 1
  return (
    <Practice
      homeState={homeState}
      heardSample={heardSample}
      offlineHint={chat ? hint : null}
      {...{
        settings,
        open,
        listen,
        off,
        playing,
        rate,
        onRecord,
        chat,
        history,
        previousAnswer,
        topic: orderLatte ? {...topic, goal:'Order an iced latte. Accept equivalent phrasing. Iced tea is a different drink.'} : topic,
        sample,
        en,
        last,
      }}
    >
      {({ practice, blocked, readWord, result, text, showHint, toggle, hasClip, spoken, step, primary, shortcuts }) => {
        function next() {
          if (chat) onRespond(result, text.trim() || spoken, hasClip)
          onNext()
        }
        const count = chat ? ui("Lượt") : ui("Câu")
        return (
          <div className="training card" data-speaking-step={chat ? undefined : step}>
            {chat && (
              <div className="dialogueLinks">
                <button disabled={blocked} onClick={() => startRole('create')}>
                  <Sparkles /> {ui('Tạo hội thoại với AI')}
                </button>
                <button disabled={blocked} onClick={() => startRole('saved')}>
                  <BookOpen /> {ui('Hội thoại của tôi')}
                </button>
              </div>
            )}
            <div className="hero" style={{ '--banner': backgrounds[id % backgrounds.length] }}>
              <HeroArt id={id} />
              <div className="heroText">
                <div className="ieltsLessonLevel">
                  <div className="tag">
                    <span className="bars">
                      <i />
                      <i />
                      <i />
                    </span>
                    {topic.level} · {ui(levels[topic.level])}
                  </div>
                  {ieltsReference(topic.level) && <span className="ieltsBadge">{ieltsReference(topic.level)}</span>}
                </div>
                <h2>{ui(topic.name)}</h2>
                <div className="segment">
                  <span>
                    {count} {index + 1}/{length}
                  </span>
                  <div>
                    {Array.from({ length }, (_, i) => (
                      <i key={i} className={i <= index ? 'done' : ''} />
                    ))}
                  </div>
                </div>
              </div>
            </div>
            <div className="exercise">
              {!chat && <SpeakingSteps step={step} completed={completed} />}
              {chat && (
                <div className="role">
                  <MessageCircle size={17} />{' '}
                  {ui(
                    [
                      'Nhân viên pha chế',
                      'Nhân viên sân bay',
                      'Đồng nghiệp',
                      'Nhân viên bán hàng',
                      'Nhân viên phục vụ',
                      'Bạn mới',
                      'Tài xế xe buýt',
                      'Lễ tân khách sạn',
                      'Lễ tân tiệm tóc',
                      'Điều dưỡng',
                      'Giáo viên',
                      'Quản lý tòa nhà',
                      'Nhân viên hỗ trợ',
                      'Bạn đồng hành',
                      'Người bán trái cây',
                      'Người bạn ở ga',
                      'Đồng nghiệp',
                      'Đồng nghiệp cùng ca',
                      'Nhân viên đổi trả',
                      'Người phỏng vấn',
                      'Hàng xóm',
                      'Trưởng nhóm',
                    ][id] ?? "Người đối thoại"
                  )}
                </div>
              )}
              {orderLatte && <p className="taskGoal">{ui("Mục tiêu · Gọi một ly latte đá")}</p>}
              <h3 lang="en" className={en.length > 40 ? 'long' : ''} aria-label={en}>
                {chat
                  ? en
                  : en.split(/([a-zA-Z']+)/).map((word, i) =>
                      i % 2 ? (
                        <button
                          type="button"
                          key={i}
                          className={playing === 'word-' + word ? 'word sounding' : 'word'}
                          aria-label={ui('Nghe từ {word}', { word })}
                          title={ui('Nghe từ {word}', { word })}
                          disabled={blocked}
                          onClick={() => readWord(word)}
                        >
                          {word}
                        </button>
                      ) : (
                        word
                      ),
                    )}
              </h3>
              {!chat && <div className="ipa">/{ipa}/</div>}
              <LessonTranslation key={'translation-' + en} value={chat ? question.vi : vi} />
              {!chat && <p className="wordHint">{ui("Chạm vào một từ để nghe riêng từ đó.")}</p>}
              <div className="tools">
                <button
                  className="sample"
                  ref={shortcuts?.sample}
                  title={shortcuts ? ui(playing === 'model' ? 'Dừng phát' : 'Nghe mẫu') + ' · Space' : undefined}
                  aria-keyshortcuts={shortcuts ? 'Space' : undefined}
                  data-primary={primary === 'sample' || undefined}
                  disabled={blocked}
                  onClick={() => {
                    const recording = question?.custom
                      ? null
                      : topicAudio(id + '-' + (chat ? 'q' : '') + index, en)
                    // Lines without a shipped MP3 use the configured AI voice, then fall back to the device.
                    listen('model', en, recording, rate, false, {
                      voice: recording ? 'device' : settings.voice,
                      onComplete: () => setHeardSample(true),
                    })
                  }}
                >
                  {playing === 'model' ? <Pause size={19} /> : <Volume2 size={20} />}{' '}
                  {playing === 'model' ? ui("Dừng phát") : ui("Nghe mẫu")}
                </button>
                <SpeedSelect label={ui("Tốc độ nghe")} {...{ rate, setRate, off }} disabled={blocked} />
              </div>
              {chat && <CardButton key={en} front={en} back={question.vi} source={topic.name} />}
              {chat && hint && (
                <div className="prompt">
                  <button onClick={() => toggle(!showHint)}>
                    <Lightbulb />
                    {showHint ? ui("Ẩn gợi ý") : ui("Gợi ý trả lời")}
                  </button>
                  {showHint && <p>{hint}</p>}
                </div>
              )}
              {practice}
              {!chat && <CardButton key={en} front={en} back={vi} source={topic.name} />}
              {chat && (
                <button className="tryRole" disabled={blocked} onClick={() => startRole('preset')}>
                  <MessagesSquare size={17} />
                  {ui("Nhập vai theo mục tiêu")}
                  <ChevronRight size={16} />
                </button>
              )}
            </div>
            <div className="foot row">
              <button disabled={blocked || !index} onClick={onPrev} ref={shortcuts?.previous}
                title={shortcuts ? ui('Câu trước') + ' · ←' : undefined}
                aria-keyshortcuts={shortcuts ? 'ArrowLeft' : undefined}>
                <ArrowLeft />
                {ui(chat ? 'Lượt trước' : 'Câu trước')}
              </button>
              {chat ? (
                <button
                  aria-label={ui("Luyện lại từ đầu")}
                  className="save"
                  disabled={blocked}
                  onClick={() => open('restart')}
                >
                  <RotateCcw /> <span>{ui("Làm lại")}</span>
                </button>
              ) : (
                <button className={'save ' + (star ? 'marked' : '')} onClick={save} aria-pressed={star}
                  ref={shortcuts?.save} title={ui(star ? 'Bỏ lưu' : 'Lưu câu') + ' · S'} aria-keyshortcuts="S">
                  <Bookmark fill={star ? 'currentColor' : 'none'} />
                  {star ? ui("Đã lưu") : ui("Lưu câu")}
                </button>
              )}
              <button disabled={blocked} className="primary" onClick={next} data-primary={primary === 'next' || undefined}
                ref={shortcuts?.next} title={shortcuts ? ui(last ? 'Kết thúc' : 'Câu tiếp') + ' · →' : undefined}
                aria-keyshortcuts={shortcuts ? 'ArrowRight' : undefined}>
                {ui(last ? 'Kết thúc' : chat ? 'Lượt tiếp' : 'Câu tiếp')}
                <ArrowRight />
              </button>
            </div>
          </div>
        )
      }}
    </Practice>
  )
}
function Practice({
  settings,
  open,
  listen,
  off,
  playing,
  rate,
  onRecord,
  previousAnswer = '',
  offlineHint,
  homeState,
  heardSample,
  chat = false,
  history,
  topic = { level: 'A2' },
  sample,
  en,
  last,
  reference,
  interview,
  reading,
  voice,
  children,
}) {
  const ui = useUiText()
  const [replacing, replace] = useState(false)
  const [replayed, setReplayed] = useState(false)
  function acceptRecording(blob) {
    const url = URL.createObjectURL(blob)
    setClip({blob,url})
    setReplayed(false)
    replace(false)
    showMicIssue('')
    heard(null)
    setText('')
    edit(false)
    feedback(null)
    setCompare(false)
    setError('')
    if (!clip) onRecord()
  }
  const [compare, setCompare] = useState(false)
  const [micIssue, showMicIssue] = useState('')
  const limit = interview || reading ? 90 : 45
  async function importRecording(file) {
    if (blocked) return
    off()
    showMicIssue('')
    setStage('decoding')
    setError('')
    const control = new AbortController()
    recorder.current = { control }
    try {
      const blob = await fileRecording(file, limit)
      if (control.signal.aborted) return
      showMicIssue('')
      acceptRecording(blob)
    } catch (e) {
      if (!control.signal.aborted) setError(e.message)
    } finally {
      if (!control.signal.aborted) setStage('idle')
    }
  }
  const [stage, setStage] = useState('idle')
  const [level, setLevel] = useState(0)
  const [time, setTime] = useState(0)
  const [clip, setClip] = useState(null)
  const [recognition, heard] = useState(null)
  const spoken = recognition?.text || ''
  const [live, stream] = useState(false)
  const [partial, preview] = useState('')
  const ready = settings.provider === 'gemini' && settings.key && settings.confirmed
  const [listening, recognize] = useState(false)
  const [regionBlocked, setRegionBlocked] = useState(false)
  const [manualSpeechFailed, setManualSpeechFailed] = useState(false)
  const [reviewStatus, setReviewStatus] = useState(null)
  const disclosureId = React.useId()
  const [error, setError] = useState('')
  const [text, setText] = useState(previousAnswer)
  const [writing, edit] = useState(!!previousAnswer)
  const [result, feedback] = useState(null)
  const [showHint, toggle] = useState(false)
  const [busy, wait] = useState(false)
  const recorder = useRef(),
    request = useRef(),
    panel = useRef()
  const recording = stage === 'recording',
    blocked = stage !== 'idle' || busy
  const markMic = React.useContext(MicActivity)
  const micId = React.useId()
  const micActive = recording || stage === 'waiting'
  useLayoutEffect(() => {
    if (!micActive) return
    markMic?.(micId, true)
    return () => markMic?.(micId, false)
  }, [markMic, micId, micActive])
  const step = clip && !replacing ? 2 : heardSample || recording || replacing ? 1 : 0
  const primary = !homeState ? null : step === 0 ? 'sample' : step === 1 ? 'mic' : replayed ? 'next' : 'replay'
  const gem = settings.provider === 'gemini'
  const typed = writing || (!gem && !!clip)
  const hasInput = clip || typed
  const backup = canUseGroqBackup(settings)
  const groqSpeechReady = settings.groqConfirmed && settings.groq?.some(Boolean)
  const prefersGroqRecording = gem && settings.groqRecorded === true && (ready || groqSpeechReady)
  const autoReview = !!clip && canRetryRecording(settings)
  const needsSpeechRecovery = !!(clip && (prefersGroqRecording || (ready && regionBlocked && !autoReview)))
  // Invalidate synchronously when committing settings, not on the next
  // animation frame. A transport may ignore abort or finish parsing late.
  useLayoutEffect(() => {
    wait(false)
    recognize(false)
    preview('')
    stream(false)
    setRegionBlocked(false)
    setManualSpeechFailed(false)
    setReviewStatus(null)
    return () => {
      const pending = request.current
      request.current = null
      pending?.abort()
      recorder.current?.live?.abort()
    }
  }, [settings])
  useLayoutEffect(
    () => () => {
      recorder.current?.control.abort()
      off()
    },
    [],
  )
  useEffect(
    () => () => {
      if (clip) URL.revokeObjectURL(clip.url)
    },
    [clip],
  )
  useEffect(() => {
    if (!recording) return
    const timer = setInterval(() => setTime((t) => t + 1), 1000)
    return () => clearInterval(timer)
  }, [recording])
  useEffect(() => {
    if (hasInput || result || error || micIssue)
      panel.current?.scrollIntoView({ behavior: 'smooth', block: 'nearest' })
  }, [!!hasInput, !!result, error, micIssue])
  useEffect(() => {
    if (stage !== 'recording' && stage !== 'waiting') return
    function interrupt() {
      if (!document.hidden) return
      recorder.current?.control.abort()
      setStage('idle')
      preview('')
      setError('Đã dừng micrô khi trang bị ẩn. Hãy thử thu lại.')
    }
    document.addEventListener('visibilitychange', interrupt)
    return () => document.removeEventListener('visibilitychange', interrupt)
  }, [stage])
  async function start() {
    if (blocked) return
    off()
    setError('')
    setTime(0)
    showMicIssue('')
    setStage('waiting')
    preview('')
    let session
    const control = new AbortController()
    // Revoking AI stops streaming without discarding an ongoing local take.
    const liveControl = live && ready ? new AbortController() : null
    control.signal.addEventListener('abort', () => liveControl?.abort(), { once: true })
    recorder.current = { control, live: liveControl }
    try {
      const stop = await record(
        control.signal,
        setLevel,
        (blob) => {
          if (control.signal.aborted) return
          setStage('idle')
          if (!blob) {
            control.abort()
            preview('')
            setError('Chưa nghe rõ giọng bạn. Hãy nói gần micrô hơn và thử lại.')
            return
          }
          acceptRecording(blob)
          if (session && !liveControl.signal.aborted) {
            wait(true)
            recognize(true)
            session.end().then((res) => {
              if (liveControl.signal.aborted) return
              if (res.error || !res.text)
                setError(res.error || 'Chế độ nhận diện trực tiếp chưa bắt được lời. Hãy thử nhận diện lại bản ghi.')
              else heard(res)
              preview('')
              wait(false)
              recognize(false)
            })
          }
        },
        interview || reading ? 90 : 45,
        liveControl
          ? (samples, sampleRate) => {
              if (liveControl.signal.aborted) return
              if (!session) {
                session = liveSession(settings, liveControl.signal, preview)
                session.result.then((res) => {
                  if (res.error && !liveControl.signal.aborted) setError(res.error)
                })
              }
              session.push(samples, sampleRate)
            }
          : undefined,
      )
      if (!control.signal.aborted && stop) {
        recorder.current.stop = stop
        setStage('recording')
      }
    } catch (err) {
      if (!control.signal.aborted) {
        setStage('idle')
        showMicIssue(err.message)
      }
    }
  }
  function reset() {
    off()
    if (clip) {
      replace(true)
      setError('')
      return
    }
    setClip(null)
    heard(null)
    preview('')
    setCompare(false)
    setText('')
    edit(false)
    feedback(null)
    setError('')
  }
  function cancelReview() {
    const pending = request.current
    request.current = null
    pending?.abort()
    wait(false)
    recognize(false)
    setReviewStatus(null)
  }
  async function submit(groqOnly = false) {
    if (request.current || blocked) return
    setManualSpeechFailed(false)
    if (groqOnly && (!needsSpeechRecovery || !groqSpeechReady)) return
    if (!groqOnly && !settings.key) {
      open('ai')
      return
    }
    off()
    setError('')
    wait(true)
    const ctrl = new AbortController()
    request.current = ctrl
    try {
      if (autoReview && !groqOnly) {
        setReviewStatus({ phase: 'prepare' })
        const blob = await speechUpload(clip.blob)
        ctrl.signal.throwIfAborted()
        const response = await reviewRecording({
          settings, interview, blob, reference: compare ? reference : null,
          transcript: spoken, topic, target: sample, question: chat ? en : null,
          history, signal: ctrl.signal,
          onTranscript: value => {
            if (request.current === ctrl && !ctrl.signal.aborted) heard(value)
          },
          onProgress: info => {
            if (request.current === ctrl && !ctrl.signal.aborted) setReviewStatus(info)
          },
        })
        if (request.current === ctrl && !ctrl.signal.aborted) feedback(response)
        return
      }
      const transcript = gem && clip ? spoken || (await recognizeClip(ctrl, groqOnly)) : ''
      const blob = groqOnly ? null : clip && gem ? await speechUpload(clip.blob) : clip?.blob
      ctrl.signal.throwIfAborted()
      const response = await analyze({
        transcript,
        settings,
        interview,
        blob,
        reference: !groqOnly && compare ? reference : null,
        text: groqOnly ? transcript : text.trim(),
        groqOnly,
        topic,
        target: sample,
        question: chat ? en : null,
        history,
        signal: ctrl,
      })
      if (request.current === ctrl && !ctrl.signal.aborted) feedback(response)
    } catch (err) {
      if (request.current === ctrl) {
        if (autoReview) {
          if (!ctrl.signal.aborted)
            setError(recordingMessage(ui, err.cause || { provider: 'Gemini', phase: 'transcribe' }))
          return
        }
        if (err.cause?.kind === 'region' && err.cause?.model === 'gemini-transcribe-1') setRegionBlocked(true)
        setError(err.message)
      }
    } finally {
      if (request.current === ctrl) {
        request.current = null
        wait(false)
        setReviewStatus(null)
      }
    }
  }
  async function recognizeClip(ctrl, whisper = false) {
    recognize(true)
    const timer = setTimeout(() => ctrl.abort(), 50000)
    try {
      const audio = await speechUpload(clip.blob)
      const res = await (whisper ? transcribeWhisper : transcribe)(settings, audio, ctrl.signal)
      ctrl.signal.throwIfAborted()
      heard(res)
      return res.text
    } catch (e) {
      throw Error(
        e.name === 'AbortError'
          ? 'Đã hết thời gian chờ chép lời.'
          : e instanceof TypeError
            ? 'Không kết nối được dịch vụ chép lời.'
            : e.message,
        { cause: e.cause },
      )
    } finally {
      clearTimeout(timer)
      if (request.current === ctrl) recognize(false)
    }
  }
  async function checkWords(whisper = false) {
    off()
    setManualSpeechFailed(false)
    wait(true)
    setError('')
    const ctrl = new AbortController()
    request.current = ctrl
    try {
      await recognizeClip(ctrl, whisper)
    } catch (e) {
      if (request.current === ctrl) {
        setManualSpeechFailed(!whisper)
        if (e.cause?.kind === 'region' && e.cause?.model === 'gemini-transcribe-1') setRegionBlocked(true)
        setError(e.message)
      }
    } finally {
      if (request.current === ctrl) {
        request.current = null
        wait(false)
      }
    }
  }
  function readWord(word) {
    listen('word-' + word, word, wordAudio(word), Math.min(1, rate))
  }

  function toggleRecording() {
    if (stage === 'waiting') {
      recorder.current.control.abort()
      setStage('idle')
    } else if (recording) recorder.current.stop()
    else if (!blocked) {
      if (clip) replace(true)
      start()
    }
  }
  const shortcuts = useSpeakingShortcuts(!!homeState, toggleRecording)
  const micLabel = stage === 'waiting' ? ui('Hủy yêu cầu micrô') : recording ? ui('Dừng ghi âm') : ui('Ghi âm')
  const practice = (
    <div ref={panel} className="practice">
      {(!hasInput || replacing) && (
        <div className={'recorder ' + (recording ? 'live' : '')}>
          {replacing && <div className="keepTake">{ui("Bản cũ được giữ đến khi có bản thu mới.")}
          {stage !== 'decoding' && <button className="keyLink" onClick={()=>{
            recorder.current?.control.abort()
            setStage('idle')
            replace(false)
            showMicIssue('')
            setError('')
            preview('')
          }}>{ui("Giữ bản cũ")}</button>}</div>}
          <div className="sound">
            <Wave level={recording ? level : null} />
            <button
              className="mic"
              data-primary={primary === 'mic' || undefined}
              disabled={stage === 'decoding' || busy}
              aria-label={micLabel}
              aria-keyshortcuts={shortcuts ? 'R' : undefined}
              title={shortcuts ? micLabel + ' · R' : undefined}
              onClick={toggleRecording}
            >
              {stage === 'waiting' ? (
                <LoaderCircle className="spin" />
              ) : recording ? (
                <Square fill="currentColor" size={23} />
              ) : (
                <Mic size={34} strokeWidth={2.3} />
              )}
            </button>
            <Wave right level={recording ? level : null} />
          </div>
          <div aria-live="polite">
            {stage === 'waiting'
              ? ui("Đang mở micrô · Nhấn để hủy")
              : recording
                ? Math.floor(time / 60) +
                  ':' +
                  String(time % 60).padStart(2, '0') +
                  (interview || reading ? ' / 1:30' : ' / 0:45') +
                  ' · ' + ui('Nhấn để dừng')
                : ui("Nhấn để ghi âm")}
          </div>
          {ready && stage === 'idle' && (
            <div className="liveChoice">
              <LiveDisclosure />
              <button className="keyLink" aria-pressed={live} onClick={() => stream(!live)}>
                <i />
                {ui("Nhận diện trực tiếp · Google")}
              </button>
              {live && <small>{ui("Khi ghi, micrô gửi âm thanh trực tiếp tới Google.")}</small>}
            </div>
          )}
          {recording && live && ready && (
            <p className="liveText" lang="en">
              {partial || ui("Đang nghe…")}
            </p>
          )}
          {micIssue && stage === 'idle' && <MicHelp message={micIssue} onRetry={start} />}
          {(stage === 'idle' || stage === 'decoding') && (
            <FileRecording limit={limit} onPick={importRecording} busy={stage === 'decoding'} />
          )}
          {chat && !blocked && !clip && (
            <button
              className="write"
              onClick={() => {
                edit(true)
                showMicIssue('')
                setError('')
              }}
            >
              <PencilLine />
              {ui("Nhập câu trả lời")}
            </button>
          )}
        </div>
      )}
      {hasInput && (
        <div className="review" inert={stage !== 'idle'}>
          <div className="actions">
            {clip && (
              <button className="bordered" disabled={busy} data-primary={primary === 'replay' || undefined}
                onClick={() => listen('me', '', clip.url, 1, false, { onComplete: () => setReplayed(true) })}>
                {playing === 'me' ? <Pause /> : <Play />}{ui("Nghe lại")}
              </button>
            )}
            {!replacing && <button className="bordered" disabled={busy} onClick={reset}>
              <RotateCcw />
              {clip ? (chat ? ui("Thử lại lượt này") : ui("Ghi lại")) : ui("Nói bằng micrô")}
            </button>}
          </div>
          {clip && (
            <a className="keyLink downloadAudio" href={clip.url} download="Speakly.wav">
              {ui("Tải bản ghi WAV")}
            </a>
          )}
          {clip && ready && !needsSpeechRecovery && (!spoken || recognition.source !== 'Gemini Transcribe 1') && (
            <>
              <button className="sttBtn" disabled={busy} onClick={() => checkWords()}>
                {listening
                  ? ui("Đang chép…")
                  : spoken
                    ? recognition.source === 'Gemini Transcribe Live 1'
                      ? ui("Nhận diện lại từng từ")
                      : ui("Chép lại bằng Gemini")
                    : chat
                      ? ui("Chép lời với Gemini")
                      : ui("Kiểm tra từ đã đọc")}
              </button>
              <small>{ui("Google chỉ nhận bản ghi, không xem trước câu mẫu.")}</small>
            </>
          )}
          {clip && ready && (!autoReview || manualSpeechFailed) && !needsSpeechRecovery && !spoken && error && settings.groqConfirmed && (
            <section className="backupSpeech">
              <button className="sttBtn" disabled={busy} onClick={() => checkWords(true)}>
                {ui("Chép bằng Groq")}
              </button>
              <small>
                {ui('Nút này chỉ gửi bản ghi cho Groq để chép lời, không yêu cầu nhận xét.')}
              </small>
            </section>
          )}
          {clip && recognition && (
            <Recognition
              target={chat ? null : sample}
              recording={recognition}
              {...{ clip, listen, readWord }}
              disabled={busy}
            />
          )}
          {typed && !result && (
            <label className="answer">
              {clip ? ui(settings.provider === 'compatible' ? 'Nhập lời vừa nói để API riêng sửa cách dùng từ' : 'Nhập lời vừa nói để OpenRouter sửa cách dùng từ') : ui("Câu trả lời của bạn")}
              <textarea
                autoFocus
                lang="en"
                maxLength={interview ? 2400 : 800}
                value={text}
                placeholder={ui("Nhập câu trả lời tiếng Anh…")}
                disabled={busy}
                onChange={(e) => setText(e.target.value)}
              />
            </label>
          )}
          {gem && clip && reference && !result && settings.key && !needsSpeechRecovery && (
            <label className="compare">
              <input
                type="checkbox"
                disabled={busy}
                checked={compare}
                onChange={(e) => setCompare(e.target.checked)}
              />{' '}
              {ui("Gửi kèm đoạn thoại gốc để Gemini so sánh phát âm và ngữ điệu")}
            </label>
          )}
          {!result ? needsSpeechRecovery ? (
            <section className="backupSpeech">
              <p>{ui(regionBlocked
                ? 'Gemini từ chối chép lời theo khu vực. Bạn không cần ghi lại.'
                : 'Bạn đã chọn Groq cho bản ghi. Bước này không gọi Gemini.')}</p>
              <button className="primary" disabled={busy} onClick={() =>
                groqSpeechReady ? submit(true) : open('ai')}>
                {ui(groqSpeechReady
                  ? spoken ? 'Nhận xét bản chép lời bằng Groq' : 'Chép lời và nhận xét bằng Groq'
                  : 'Cài đặt Groq để tiếp tục')}
              </button>
              <small>{ui(spoken
                ? 'Groq chỉ nhận bản chép lời và ngữ cảnh để nhận xét. Không chấm phát âm.'
                : 'Chỉ khi bạn bấm nút này, Groq mới nhận bản ghi để chép lời. Nhận xét dựa trên văn bản, không chấm phát âm.')}</small>
            </section>
          ) : !settings.key ? (
            (clip || text.trim()) && !replacing && (
              <OfflineFeedback key={clip?.url} sample={chat ? offlineHint : sample} chat={chat} />
            )
          ) : (
            <>
              {clip && ready && groqSpeechReady && !autoReview && !busy && (
                <button type="button" className="keyLink" onClick={() => open('ai')}>
                  {ui('Bật dự phòng bản ghi trong Cài đặt AI')}
                </button>
              )}
              {autoReview && !reviewStatus && (
                <small id={disclosureId}>
                  {ui(spoken
                    ? 'Gemini nhận bản ghi. Nếu Gemini lỗi, Groq chỉ nhận bản chép lời và ngữ cảnh để nhận xét.'
                    : 'Khi bấm, Gemini nhận bản ghi. Nếu có lỗi, Groq có thể nhận bản ghi để chép lời và văn bản kèm ngữ cảnh để nhận xét.')}{' '}
                  {ui('Groq có thể thử lại sau ít nhất 5 giây, rồi Gemini thử lần cuối. Tắt dự phòng bản ghi trong Cài đặt AI.')}{' '}
                  {compare && ui('Chỉ Gemini nhận mẫu phim.')}
                </small>
              )}
              <button
                className="primary"
                disabled={busy || (typed && !text.trim())}
                aria-describedby={autoReview && !reviewStatus ? disclosureId : undefined}
                onClick={() => submit()}
              >
                {busy ? <LoaderCircle className="spin" /> : <Sparkles />}
                {busy && !listening
                  ? ui("Đang phân tích…")
                  : backup || autoReview
                    ? ui('Nhận xét với Gemini hoặc Groq')
                    : ui('Nhận xét với {provider}', { provider: gem ? 'Gemini' : settings.provider === 'compatible' ? 'OpenAI-compatible' : 'OpenRouter' })}
              </button>
              {reviewStatus && (
                <>
                  <small role="status">{reviewStatus.phase === 'prepare'
                    ? ui('Đang chuẩn bị bản ghi…') : recordingMessage(ui, reviewStatus)}</small>
                  <button type="button" className="keyLink" onClick={cancelReview}>{ui('Hủy nhận xét')}</button>
                </>
              )}
              {backup && !autoReview && (
                <small>
                  {ui('Nếu Gemini bận hoặc hết lượt, Groq chỉ nhận văn bản của lượt này, gồm ngữ cảnh và câu trả lời hoặc bản chép lời. Không gửi âm thanh dự phòng. Có thể tắt trong Cài đặt AI.')}
                </small>
              )}
              {!autoReview && <small>
                {gem && clip && settings.key && !spoken
                  ? ui('Gemini chép lời rồi nghe bản ghi để nhận xét (2 yêu cầu, chưa tính lần thử lại).') +
                    (compare ? ' ' + ui('Gửi cả mẫu phim khi nhận xét.') : '')
                  : typed
                    ? ui('Chỉ văn bản được gửi khi bạn yêu cầu nhận xét.')
                    : reference
                      ? ui(compare
                        ? 'Khi nhận xét, Gemini nhận bản ghi, phần phụ đề đã chọn và đoạn âm thanh gốc.'
                        : 'Khi nhận xét, Gemini nhận bản ghi, phần phụ đề đã chọn.')
                      : ui('Bản ghi sẽ được gửi tới Gemini khi bạn yêu cầu nhận xét.')}
              </small>}
            </>
          ) : (
            <div className="result" aria-live="polite">
              <h4>
                <Sparkles />
                {ui("Nhận xét của AI")}
              </h4>
              {!recognition && (
                <>
                  <strong>{ui("Bạn nói")}</strong>
                  <p lang="en">{result.transcript}</p>
                </>
              )}
              {result.meaning && <><strong>{ui("Mục tiêu giao tiếp")}</strong><p>{result.meaning}</p></>}
              {result.pronunciation && (
                <>
                  <strong>{ui("Phát âm")}</strong>
                  <p>{result.pronunciation}</p>
                </>
              )}
              {result.focus && (
                <button className="focusWord" onClick={() => readWord(result.focus)}>
                  <Volume2 />
                  Luyện từ “{result.focus}”
                </button>
              )}
              {result.content && (
                <>
                  <strong>{ui("Nội dung phỏng vấn")}</strong>
                  <p>{result.content}</p>
                </>
              )}
              {result.usage && (
                <>
                  <strong>{ui("Cách dùng từ")}</strong>
                  <p>{result.usage}</p>
                </>
              )}
              {result.suggestion && (
                <>
                  <strong>{ui("Gợi ý diễn đạt")}</strong>
                  <p lang="en">
                    {result.suggestion}{' '}
                    <button
                      aria-label={ui("Nghe gợi ý")}
                      onClick={() =>
                        listen('suggestion', result.suggestion, null, rate, false, { voice })
                      }
                    >
                      <Volume2 />
                    </button>
                  </p>
                </>
              )}
              {chat && last && result.reply && <p>{result.reply}</p>}
              {result.model && (
                <small>
                  {result.provider === 'Groq'
                    ? ui('Groq · {model} · Chỉ nhận xét văn bản, không chấm phát âm.', result)
                    : result.textOnly
                      ? ui('Gemini · {model} · Chỉ nhận xét văn bản, không chấm phát âm.', result)
                    : result.model === result.requestedModel
                      ? ui('Model: {model}', result)
                      : ui('Đã dùng {model} thay cho {requestedModel}.', result)}
                </small>
              )}
            </div>
          )}
        </div>
      )}
      {error && (
        <div className="error" role="alert">
          <Info />
          {ui(error)}
        </div>
      )}
    </div>
  )
  return children({
    practice,
    step,
    primary,
    shortcuts,
    blocked,
    recording,
    replacing,
    readWord,
    result,
    text,
    showHint,
    toggle,
    clip,
    spoken,
    hasClip: !!clip,
    writing,
  })
}
function App() {
  const ui = useUiText()
  const sync = useProgressSync()
  const [roleplay, role] = useState(false)
  const [screen, navigate] = useState(screenFromHash)
  // The routine has its own history entry, but lives under Today → Speaking.
  const inRoutine = screen === fiveMinuteScreen
  const inAdvanced = screen === advancedScreen
  const navScreen = inRoutine ? 0 : screen
  const catalog = useCurriculum(screen)
  const { topic: topics, sentences, film, dialogue, lesson, situation } = catalog.data
  const dictation = React.useMemo(() => dictationBank(film, dialogue), [film, dialogue])
  const prompts = React.useMemo(() => routinePrompts(lesson, situation), [lesson, situation])
  const publicRoutineIds = React.useMemo(() => prompts.map(({ id }) => id), [prompts])
  useEffect(() => {
    document.title = `${ui(nav[screen][0])} · Speakly`
  }, [screen, ui])
  const [revision, refresh] = useState(0)
  const [libNotice, say] = useState('')
  useEffect(() => {
    if (libNotice) {
      const timer = setTimeout(() => say(''), 4500)
      return () => clearTimeout(timer)
    }
  }, [libNotice])
  const [id, setId] = useState(0)
  const [index, move] = useState(0)
  const [dialog, modal] = useState('')
  const studioDraft = useRef(null)
  const activeMics = useRef(new Set())
  const [micInUse, setMicInUse] = useState(false)
  const markMic = React.useCallback((id, active) => {
    if (active) activeMics.current.add(id)
    else activeMics.current.delete(id)
    setMicInUse(activeMics.current.size > 0)
  }, [])
  const reportAdvancedMic = React.useCallback(active => markMic('advanced', active), [markMic])
  useLayoutEffect(() => () => reportAdvancedMic(false), [inAdvanced, reportAdvancedMic])
  const [studioDraftRevision, reviseStudioDraft] = useState(0)
  const [dialogueDraft, setDialogueDraft] = useState(null)
  const [settings, setSettings] = useState(() => {
    const defaults = { ...initial, groqRecordingFallback: recordingPreference() }
    try {
      defaults.groqFallback = localStorage.getItem(groqOptOut) !== '1'
      defaults.groqRecorded = localStorage.getItem(groqRecordingPreference) === '1'
      const saved = JSON.parse(localStorage.getItem(settingsStorageKey))
      if (saved?.remember === true) {
        const prefs = preferences(saved)
        // Migrate earlier versions that persisted credentials in plain text.
        localStorage.setItem(settingsStorageKey, JSON.stringify(prefs))
        return { ...defaults, ...prefs }
      }
    } catch {}
    return defaults
  })
  const [managedSignIn, setManagedSignIn] = useState(false)
  const [policyError, setPolicyError] = useState(false)
  const policyChannel = useRef(null)
  useLayoutEffect(() => {
    // A settings change invalidates Practice's active request and sleep via
    // its layout-effect cleanup. Other tabs can revoke but never grant here.
    const revoke = () => setSettings(old => old.groqRecordingFallback
      ? { ...old, groqRecordingFallback: false } : old)
    const changed = event => {
      if (event.key === null || (event.key === recordingBackupKey && !recordingPreference())) revoke()
    }
    window.addEventListener('storage', changed)
    try {
      const channel = new BroadcastChannel(recordingBackupKey)
      channel.onmessage = event => { if (event.data === 'off') revoke() }
      policyChannel.current = channel
    } catch {}
    if (!recordingPreference()) revoke()
    return () => {
      window.removeEventListener('storage', changed)
      policyChannel.current?.close()
      policyChannel.current = null
    }
  }, [])
  const [disabledAI, setDisabledAI] = useState(() => {
    try { return sessionStorage.getItem('speakly-ai-off') === '1' } catch { return false }
  })
  function toggleAI(disabled) {
    setDisabledAI(disabled)
    try {
      if (disabled) sessionStorage.setItem('speakly-ai-off', '1')
      else sessionStorage.removeItem('speakly-ai-off')
    } catch {}
  }
  function config(value) {
    if (value !== initial) {
      // An unrelated save from a stale dialog must not grant consent again.
      const { recordingChoice, ...next } = value
      if (typeof recordingChoice === 'boolean') {
        const saved = saveRecordingPreference(recordingChoice)
        next.groqRecordingFallback = saved && recordingChoice
        setPolicyError(!saved)
        if (!next.groqRecordingFallback) policyChannel.current?.postMessage('off')
      } else next.groqRecordingFallback = settings.groqRecordingFallback && recordingPreference()
      value = next
    }
    if (value !== initial && value.provider === 'gemini' && value.key && !isSlot(value.key)) {
      // An explicitly entered Gemini key is used directly, even if the site's
      // managed counts arrive later. Never mix a private key and relay slots.
      value = { ...value, automatic: false, spares: (value.spares || []).filter(key => !isSlot(key)) }
    }
    if (settings.key !== value.key || !sameKeys(settings.spares, value.spares)) resetKeyOrder('Gemini')
    if (!sameKeys(settings.groq, value.groq)) resetKeyOrder('Groq')
    clearVoice()
    toggleAI(value === initial)
    setSettings(value === initial ? {
      ...initial, groqFallback: settings.groqFallback, groqRecorded: settings.groqRecorded,
      groqRecordingFallback: settings.groqRecordingFallback,
    } : value)
    try {
      if (value.groqFallback === false) localStorage.setItem(groqOptOut, '1')
      if (value.groqFallback === true) localStorage.removeItem(groqOptOut)
      if (value.groqRecorded === true) localStorage.setItem(groqRecordingPreference, '1')
      if (value.groqRecorded === false) localStorage.removeItem(groqRecordingPreference)
      if (value.remember && !value.automatic && !value.pending) {
        localStorage.setItem(settingsStorageKey, JSON.stringify(preferences(value)))
      } else {
        localStorage.removeItem(settingsStorageKey)
      }
    } catch {}
  }
  useEffect(() => {
    const controller = new AbortController()
    if (disabledAI) return
    defaults(controller.signal)
      .then((pool) => {
        if (!pool || controller.signal.aborted) return
        setManagedSignIn(pool.managedSignIn === true)
        if (!pool.gemini.length && !pool.groq.length) return
        setSettings((old) => {
          if (controller.signal.aborted) return old
          if (pool.geminiRender && old.provider === 'gemini' && (old.key || old.groqConfirmed)) {
            return { ...old, geminiRender: true }
          }
          return !old.key && !old.groqConfirmed
            ? {
                ...old,
                key: pool.gemini[0] || '',
                confirmed: !!pool.gemini.length,
                spares: pool.gemini.slice(1),
                groq: pool.groq,
                groqConfirmed: !!pool.groq.length,
                orpheus: pool.orpheus,
                voice: pool.gemini.length ? 'gemini' : 'groq',
                automatic: true,
                geminiRender: pool.geminiRender,
              }
            : old
        })
      })
      .catch(() => {})
    return () => controller.abort()
  }, [disabledAI])
  const [localMovie, setMovie] = useState(null)
  const [dictationSource, setDictationSource] = useState(null)
  const [position, setPosition] = useState({ movie: 0, index: 0, offset: 0 })
  useEffect(() => () => localMovie?.media?.close?.(), [localMovie])
  const resumeSpeaking = useLessonPosition(screen === 0 ? 'topic' : screen === 3 ? 'film' : null,
    screen === 0 ? topics : film, screen === 0 ? id : position.movie,
    screen === 0 ? index : position.index, catalog.pending, (slot, line) => {
      if (screen === 0) { setId(slot); move(line) }
      else setPosition({ movie: slot, index: line, offset: 0 })
    })
  const [results, saveResults] = useLocal('speakly-dictation', [])
  const [bookmarks, store] = useLocal('speakly-stars', [])
  const saved = bookmarks.filter(key => Object.hasOwn(sentences, key))
  const [stats, update] = useLocal('speakly-stats', { days: {}, done: [] })
  const [rate, setRate] = useLocal('speakly-rate', 1)
  const [playing, play] = useState('')
  const [error, warn] = useState('')
  const [turns, change] = useState([])
  const [session, restart] = useState(0)
  const current = useRef()
  // Keep the question list, hints and turns from the same conversation.
  // A later catalog page may replace this topic with a shorter exercise.
  const [conversation, pinConversation] = useState(null)
  const chat = screen === 1,
    topic = (chat && conversation) || topics[id],
    key = sentenceKey(topic, id, index)
  const question = chat ? turns[index - 1]?.next || topic.questions[index] : null
  useLayoutEffect(() => {
    if (chat && !catalog.pending && !conversation) pinConversation(topic)
  }, [chat, catalog.pending, topic, conversation])
  const playback = useRef(null)
  function off() {
    playback.current?.abort()
    playback.current = null
    const a = current.current
    current.current = null
    a?.pause?.()
    window.speechSynthesis?.cancel()
    play('')
  }
  async function listen(token, text, url, speed = 1, loop = false, options = {}) {
    off()
    warn('')
    if (playing === token || playing === 'loading:' + token) return
    const ctrl = new AbortController()
    playback.current = ctrl
    const signal = ctrl.signal
    const active = () => !signal.aborted
    const urls = []
    signal.addEventListener('abort', () => urls.forEach((u) => URL.revokeObjectURL(u)), { once: true })
    function finish() {
      if (!active()) return
      ctrl.abort()
      play('')
      current.current = null
    }
    function fail() {
      if (!active()) return
      finish()
      if (options.onFailure) options.onFailure()
      else warn('Không phát được âm thanh. Hãy thử giọng khác hoặc nhấn phát lại.')
    }
    const clips = []
    function next() {
      if (!active()) return
      const src = clips.shift()
      if (!src) {
        finish()
        options.onComplete?.()
        return
      }
      const audio = new Audio(window.speaklyAudio?.[src] ?? src)
      current.current = audio
      audio.loop = loop
      audio.playbackRate = src === options.after ? 1 : speed
      if (options.onTime)
        audio.ontimeupdate = () => {
          if (active()) options.onTime(audio.currentTime)
        }
      if (options.from) audio.currentTime = options.from
      if (options.to) {
        let cutoff
        // Stop against the media clock, not wall time: buffering can pause
        // playback, and seeking to a later lyric is asynchronous.
        function checkBoundary() {
          clearTimeout(cutoff)
          if (!active() || audio.paused) return
          const remaining = options.to - audio.currentTime
          if (remaining > 0.01) {
            cutoff = setTimeout(checkBoundary, (1000 * remaining) / speed)
            return
          }
          audio.pause()
          finish()
        }
        audio.onplaying = checkBoundary
        audio.onwaiting = () => clearTimeout(cutoff)
        signal.addEventListener('abort', () => clearTimeout(cutoff), { once: true })
      }
      audio.onended = next
      audio.onerror = fail
      audio.play().catch(fail)
    }
    function fallback() {
      if (!active()) return
      play(token)
      if (url) clips.push(url)
      if (options.after) clips.push(options.after)
      if (url) return next()
      function noVoice() {
        if (!active()) return
        finish()
        if (options.onFailure) options.onFailure()
        else warn('Không phát được giọng thiết bị. Hãy cài giọng tiếng Anh hoặc chọn giọng AI trong Cài đặt AI.')
      }
      if (!text || !window.speechSynthesis || !window.SpeechSynthesisUtterance) return noVoice()
      const utterance = new SpeechSynthesisUtterance(text)
      utterance.lang = 'en-US'
      if (options.deviceVoice) utterance.voice = options.deviceVoice
      utterance.rate = speed
      current.current = utterance
      utterance.onend = next
      utterance.onerror = noVoice
      try { window.speechSynthesis.speak(utterance) } catch { noVoice() }
    }
    const voice = options.voice || 'device'
    if (voice === 'device') return fallback()
    play('loading:' + token)
    const timeout = new AbortController()
    const timer = setTimeout(() => timeout.abort(), 60000)
    signal.addEventListener('abort', () => timeout.abort(), { once: true })
    try {
      const blobs = await speech({ ...settings, voice }, text, timeout.signal)
      if (!active()) return
      for (const blob of blobs) urls.push(URL.createObjectURL(blob))
      clips.push(...urls)
      if (options.after) clips.push(options.after)
      play(token)
      next()
    } catch (e) {
      if (!active()) return
      warn(
        (e.name === 'AbortError'
          ? 'Tạo giọng quá thời gian.'
          : e instanceof TypeError
            ? 'Không kết nối được dịch vụ giọng đọc.'
            : e.message) + ' Đang dùng bản thu hoặc giọng thiết bị.',
      )
      fallback()
    } finally {
      clearTimeout(timer)
    }
  }
  function open(name) {
    if ((name === 'studio' || name === 'ipa' || name === 'word-traps' || name === 'sound-drills' || inAdvanced) && activeMics.current.size) return
    off()
    warn('')
    modal(name)
  }
  function openDialog(name) {
    return event => {
      // Pointer activation does not focus buttons on every browser. Give
      // showModal() the actual trigger to restore on Escape or dismissal.
      event.currentTarget.focus({ preventScroll: true })
      open(name)
    }
  }
  function openStudioFromGuide(draft) {
    if (activeMics.current.size) return
    if (draft.kind === 'dialogue') {
      modal('')
      go(1)
      setDialogueDraft(draft)
      role('create')
    } else {
      studioDraft.current = draft
      reviseStudioDraft(n => n + 1)
      open('studio')
    }
  }
  const close = () => modal('')
  const closeAI = () => dialog === 'studio-ai' ? modal('studio') : close()
  function chooseSource(source) {
    off()
    // This action is available only in the library. Keep local uploads,
    // progress and bookmarks, but forget indexes into the old remote lists.
    if (topics[id].progressId) setId(0)
    move(0)
    if (position.movie !== -1) setPosition({ movie: 0, index: 0, offset: 0 })
    catalog.choose(source)
  }
  function launchTitle(movie, number, index) {
    if (movie) setMovie(movie)
    setPosition({ movie: number, index, offset: 0 })
    go(3)
  }
  function importSource(movie, persist) {
    const { file, ...active } = movie
    if (persist) active.id = newTitleId()
    setMovie(active)
    setPosition({ movie: -1, index: 0, offset: 0 })
    close()
    if (screen === 0 || screen === 4) setDictationSource('local')
    if (screen === 0) go(4)
    if (screen === 6) go(3)
    if (persist) {
      say('Đang lưu thư viện trên thiết bị…')
      addTitle({ ...movie, id: active.id })
        .then(() => {
          refresh((r) => r + 1)
          say('Đã lưu vào thư viện.')
        })
        .catch(() =>
          say(
            'Chưa lưu được vào thư viện. Kiểm tra dung lượng trình duyệt. Bài vẫn dùng được trong phiên này.',
          ),
        )
    }
  }
  function showScreen(page, topicId, sentence) {
    off()
    close()
    warn('')
    role(false)
    setDialogueDraft(null)
    navigate(page)
    pinConversation(null)
    setId(topicId)
    move(sentence)
    change([])
    restart((n) => n + 1)
  }
  function go(page, topicId, sentence, hash = routes[page]) {
    // An explicit sentence (library, saved list, etc.) always wins.
    if (page === 0 && screen !== 0 && topicId == null) resumeSpeaking()
    topicId ??= id
    sentence ??= (page === fiveMinuteScreen && screen === 0) || (page === 0 && inRoutine) ? index : 0
    const url = location.pathname + location.search + hash
    try {
      if (page !== screen) {
        window.history.replaceState({ ...window.history.state, topicId: id, remoteId: topic.progressId, sentence: index }, '', location.href)
        window.history.pushState({ topicId, remoteId: topics[topicId].progressId, sentence }, '', url)
      }
      else if (hash !== location.hash) window.history.replaceState(null, '', url)
    } catch {}
    showScreen(page, topicId, sentence)
    scrollToStart()
  }
  function openSong(songId, line = 0) {
    go(10, id, 0, '#bai-hat/' + songId + (line ? '/' + (line + 1) : ''))
  }
  const restoreScreen = useEffectEvent((event) => {
    if (location.hash === '#main-content') return
    scrollToStart()
    const page = screenFromHash()
    // Study and Songs pick their own subview on mount. History traversals
    // can fire both events; don't remount these twice for one navigation.
    if (page !== screen || (event.type === 'popstate' && (page === 8 || page === 10))) {
      const state = window.history.state
      const restored = state?.remoteId ? topics.findIndex(t => t.progressId === state.remoteId) : state?.topicId
      const topicId = Number.isInteger(restored) && topics[restored] ? restored : id
      const sentence = (page === 0 || page === fiveMinuteScreen) && Number.isInteger(state?.sentence) &&
        topics[topicId].lines[state.sentence] ? state.sentence : 0
      showScreen(page, topicId, sentence)
    }
  })
  useEffect(() => {
    const previous = history.scrollRestoration
    history.scrollRestoration = 'manual'
    const onHistory = event => restoreScreen(event)
    window.addEventListener('popstate', onHistory)
    window.addEventListener('hashchange', onHistory)
    return () => {
      history.scrollRestoration = previous
      window.removeEventListener('popstate', onHistory)
      window.removeEventListener('hashchange', onHistory)
    }
  }, [])
  function select(i) {
    if (i === id && screen !== 2) {
      close()
      return
    }
    const todo = topics[i].lines.findIndex((_, j) => !stats.done.includes(sentenceKey(topics[i], i, j)))
    go(chat ? 1 : 0, i, chat ? 0 : Math.max(0, todo))
  }
  function flip(k) {
    store((prev) => (prev.includes(k) ? prev.filter((v) => v !== k) : [k, ...prev]))
  }
  function recorded() {
    update((prev) => ({
      days: { ...prev.days, [day()]: (prev.days[day()] || 0) + 1 },
      done: screen !== 0 || prev.done.includes(key) ? prev.done : [...prev.done, key],
    }))
  }
  function respond(result, text, hasClip) {
    const existing = turns[index]
    if (existing && !result && !hasClip && existing.answer === text) return
    const next = result?.reply
      ? { en: result.reply, vi: result.translation, hint: result.hint, custom: true }
      : null
    change((prev) => [
      ...prev.slice(0, index),
      { question: question.en, answer: result?.transcript || text, next },
    ])
  }
  function step(delta) {
    if (index + delta === (chat ? topic.questions : topic.lines).length) {
      open('finish')
      return
    }
    move(index + delta)
    scrollToStart()
  }
  const heading = [
    'Luyện phát âm',
    'Luyện hội thoại',
    'Tiến độ của bạn',
    'Luyện theo phim',
    'Nghe chép chính tả',
    'Luyện phỏng vấn',
    'Thư viện',
    'Ôn tập',
    'Luyện đọc tiếng Anh',
    'Flashcard',
    'Học tiếng Anh qua bài hát',
    '',
    'Bài luyện nâng cao',
  ][screen]
  const [groupName, groupPages] = groups.find(([, pages]) => pages.includes(navScreen))
  const tip = topic.lines[index][3]
  const count = topic.lines.filter((_, j) => stats.done.includes(sentenceKey(topic, id, j))).length
  const showQuickStart = [0, 7].includes(screen)
  const { schedule, gradeSentence, now } = useReviewSchedule(true)
  const cardCounts = useCardCounts(true, now)
  const cardsDue = showQuickStart ? cardCounts?.due : 0
  const sentencesDue = showQuickStart || inRoutine ? reviewDueCount(saved, schedule, now) : 0
  const routine = migrateRoutine(readRoutine(), prompts)
  const active = routine.active?.step < 4 && publicRoutineIds.includes(routine.active.id) ? routine.active : null
  const today = routineDay(new Date(now))
  const routineDue = showQuickStart && publicRoutineIds.some(id => routine.reviews[id] <= today)
  const streakDays = streak(stats.days)
  const dictationOffset = position.movie === -1 ? position.offset : 0
  const dictationsDue = React.useMemo(
    () => showQuickStart ? mistakeCount(localMovie, dictationOffset, dictation) : 0,
    [showQuickStart, localMovie, dictationOffset, dictation],
  )
  // All recording screens update days. Only Speaking marks sentences done.
  const isNew = !stats.done.length && !Object.values(stats.days).some(count => count > 0) &&
    !bookmarks.length && !routine.active && !routine.paused?.length && !Object.keys(routine.reviews).length &&
    !cardCounts.total && !results.length && !dictationsDue
  const homeState = screen === 0 ? (isNew ? 'new' : 'returning') : undefined
  const dueItems = [
    cardsDue && [ui('{count} thẻ', { count: cardsDue }), () => go(9)],
    sentencesDue && [ui('{count} câu ôn', { count: sentencesDue }), () => go(7)],
    routineDue && [ui('Lộ trình 5 phút'), () => go(fiveMinuteScreen)],
    dictationsDue && [ui('{count} đoạn nghe chép', { count: dictationsDue }), () => go(4)],
  ].filter(Boolean)
  const sentencesTomorrow = tomorrowCount(saved, schedule, now)
  const tomorrow = routineTomorrow()
  const nextReviews = [
    sentencesTomorrow && ui('{count} câu ôn', { count: sentencesTomorrow }),
    cardCounts?.tomorrow && ui('{count} thẻ', { count: cardCounts.tomorrow }),
    publicRoutineIds.some(id => routine.reviews[id] === tomorrow) && ui('Lộ trình 5 phút'),
  ]
  const dueNotice = (
    <p className="dueToday">
      {dueItems.length ? (
        <>
          {ui("Đến hạn:")} {dueItems.map(([label, onClick], i) => (
            <React.Fragment key={label}>
              {i > 0 && ' · '}
              <button type="button" onClick={onClick}>{label}</button>
            </React.Fragment>
          ))}
        </>
      ) : ui("Không có bài đến hạn. Học bài mới nhé.")}
    </p>
  )
  const quickStart = showQuickStart && (
    <div className="quickStart">
      {(screen === 7 || isNew || (!active && dueItems.length > 0)) && (
        <button className="dailyStart" onClick={() => go(fiveMinuteScreen)}>
          <span className="dailyIcon"><Play size={20} fill="currentColor" /></span>
          <span>
            {ui(active ? "Luyện tiếp 5 phút" : "Luyện 5 phút")}
            <small>{routineDue ? ui("Đến lượt ôn · Nhắc lại bài đã học") : ui("Nghe mẫu · Sửa một điểm · Tự trả lời")}</small>
          </span>
        </button>
      )}
      {screen === 7 ? (
        <button className="shelfEntry" onClick={() => go(9)}>
          <CopyPlus size={22} /><span>{ui("Ôn flashcard")}<small>{cardCounts.label}</small></span>
        </button>
      ) : (
        <button className="shelfEntry" onClick={() => go(8, id, 0, '#kho-bai-noi')}>
          <BookOpen size={22} /><span>{ui("Kho bài nói")}<small>{ui("Giao tiếp · IELTS · Nghe chép")}</small></span>
        </button>
      )}
      {screen === 7 && dueNotice}
    </div>
  )
  const topicPicker = (
    <button className="mobileTopics bordered" aria-haspopup="dialog" onClick={openDialog('topics')}>
      <List />
      {ui("Chọn chủ đề")}
      <ChevronDown />
    </button>
  )
  function guideLearningState(sharePlan) {
    // Only these coarse, allow-listed fields may cross to the guide. Never pass
    // the catalog, settings, content, URLs, transcripts, answers, or storage objects.
    const route = screen === 1 && roleplay ? 'roleplay'
      : inRoutine ? 'five_minute'
      : screen !== 8 ? undefined
      : location.hash === '#kho-bai-noi' ? 'speaking_library'
      : location.hash === '#tai-lieu' ? 'personal_study' : undefined
    const view = {
      route,
      topicName: (screen === 0 || screen === 1) && !roleplay ? topic.name : undefined,
      lessonLevel: topic.level,
      lessonPosition: index + 1,
      lessonTotal: screen === 1 ? topic.questions.length : topic.lines.length,
      lessonRecorded: sharePlan ? count : undefined,
      source: catalog.remote ? 'tidb_selected' : 'built_in',
      sourceStatus: catalog.remote
        ? catalog.pending ? 'loading'
          : catalog.visible.some((kind) => catalog.pages[kind]?.loaded?.size) ? 'available' : 'fallback'
        : 'available',
    }
    if (!sharePlan) return view
    const routine = readRoutine().active
    return {
      ...view,
      streakDays: streak(stats.days),
      savedSentences: bookmarks.length,
      savedNotLoaded: bookmarks.length - saved.length,
      pendingRoutine: routine && publicRoutineIds.includes(routine.id)
        ? ['listen', 'record', 'respond', 'schedule'][routine.step] : undefined,
      due: {
        sentences: reviewDueCount(saved, schedule, Date.now()),
        flashcards: cardCounts?.due,
        dictationClips: mistakeCount(null, 0, dictation),
        fiveMinuteAvailable: hasDueRoutine(publicRoutineIds),
      },
    }
  }
  const studioButton = (
    <button className={'bordered aiStudioEntry' + (screen === 0 ? ' isFeatured' : '')}
      type="button" aria-haspopup="dialog" disabled={micInUse}
      aria-describedby={micInUse ? 'studio-mic-notice' : undefined} onClick={openDialog('studio')}>
      <Sparkles size={18} aria-hidden="true" /> {ui('Tạo bài luyện với AI')}
    </button>
  )
  const studioNotice = micInUse && <small id="studio-mic-notice">{ui(studioMicNotice)}</small>
  const studioEntry = <>{studioButton}{studioNotice}</>
  return (
    <MicActivity.Provider value={markMic}>
    <Curriculum.Provider value={{ ...catalog.data, dictation }}>
      <a
        className="skipLink"
        href="#main-content"
        onClick={(event) => {
          event.preventDefault()
          document.getElementById('main-content')?.focus()
        }}
      >
        {ui("Chuyển đến nội dung chính")}
      </a>
      <header>
        <div className="wrap headerTop">
          <button className="brand" aria-label="Speakly" onClick={() => screen === 0 ? scrollToStart() : go(0)}>
            <img width="36" height="36" src="/logo.svg" alt="" />
            <span className="brandText">
              <strong>Speakly</strong>
              <small>{ui("Luyện nói tiếng Anh")}</small>
            </span>
          </button>
          <div className="user">
            <UiLanguagePicker />
            {streakDays > 0 && <button
              className="streak"
              onClick={() => go(2)}
              aria-label={ui('Chuỗi {count} ngày', { count: streakDays })}
            >
              <svg viewBox="0 0 24 28" width="18" height="20" aria-hidden="true">
                <path
                  fill="#ab432d"
                  d="M10 1c5 9-6 9-4 15-2-1-2-3-2-5-7 10 1 16 8 16 10 0 14-11 7-19 0 2-1 4-2 5C19 8 15 3 10 1Z"
                />
                <path fill="#e7b78a" d="M12 12c0 6-6 7-5 11 2 5 10 4 10-2 0-4-3-6-5-9Z" />
              </svg>
              {ui('{count} ngày', { count: streakDays })}
            </button>}
            <button
              title={settings.automatic ? ui("Đã nạp cấu hình cá nhân") : undefined}
              className="bordered ai"
              aria-label={ui("Cài đặt AI")}
              disabled={inAdvanced && micInUse}
              aria-haspopup="dialog"
              onClick={openDialog('ai')}
            >
              <Settings size={16} />
              <span>{ui("Cài đặt AI")}</span>{(settings.key || settings.pending || settings.groqConfirmed) && <i />}
            </button>
            {groupPages.length === 1 && <span className="guideAnchor" />}
            {groupPages.length >= 5 && <span className="guideAnchor guideAnchorCompact" />}
          </div>
        </div>
        <div className="headerNavRow">
          <nav className="wrap" aria-label={ui("Điều hướng")}>
            <div className="primaryNav">
              {groups.map(([name, pages, Icon]) => (
                <button
                  key={name}
                  className="groupTitle"
                  aria-current={name === groupName ? 'true' : undefined}
                  onClick={() => screen === pages[0] ? scrollToStart() : go(pages[0])}
                >
                  <Icon aria-hidden="true" />
                  {ui(name)}
                </button>
              ))}
            </div>
            {groupPages.length > 1 && (
              <div className="navSubset" role="group" aria-label={ui(groupName)}>
                {groupPages.map(i => {
                  const [label, Icon] = nav[i]
                  return (
                    <button
                      key={label}
                      className="navPage"
                      aria-current={navScreen === i ? 'page' : undefined}
                      onClick={() => i === screen ? scrollToStart() : go(i)}
                    >
                      <Icon aria-hidden="true" />
                      {ui(i === 7 ? 'Ôn câu đã lưu' : label)}
                    </button>
                  )
                })}
              </div>
            )}
          </nav>
          {groupPages.length > 1 && <span className="guideAnchor guideAnchorContext" />}
        </div>
      </header>
      <main id="main-content" className="wrap" tabIndex={-1} data-user-state={homeState}>
        {!inRoutine && <div className={'pageTitle row ' + (screen === 0 ? 'speakingTitle' : [3, 4, 6].includes(screen) ? 'withSources' : '')}>
          <div className="pageTitleHeading">
            {screen !== 0 && !inAdvanced && <span className="eyebrow">{ui(groupName)}</span>}
            <h1>{ui(screen === 8 ? 'Luyện đọc và nói' : heading)}</h1>
            {screen === 0 && (
              <>
                <div className="pronunciationEntries">
                  <button className="ipaEntry" type="button" aria-haspopup="dialog" disabled={micInUse}
                    aria-label={ui('Luyện phát âm IPA')} title={ui(micInUse ? 'Dừng ghi âm trước khi luyện IPA.' : 'Luyện phát âm IPA')}
                    onClick={openDialog('ipa')}>
                    <AudioLines size={17} aria-hidden="true" />{ui('Luyện IPA')}
                  </button>
                  <button className="ipaEntry" type="button" aria-haspopup="dialog" disabled={micInUse && dialog !== 'word-traps'}
                    aria-label={ui('Từ dễ phát âm nhầm')} title={ui(micInUse ? 'Dừng ghi âm trước khi luyện từ.' : 'Từ dễ phát âm nhầm')}
                    onClick={openDialog('word-traps')}>
                    <BookOpen size={17} aria-hidden="true" />{ui('Từ dễ nhầm')}
                  </button>
                  <button className="ipaEntry" type="button" aria-haspopup="dialog" disabled={micInUse}
                    aria-label={ui('Nhịp và âm: trọng âm, âm cuối và nối âm')}
                    title={ui(micInUse ? 'Dừng ghi âm trước khi luyện từ.' : 'Trọng âm, âm cuối và nối âm')}
                    onClick={openDialog('sound-drills')}>
                    <Headphones size={17} aria-hidden="true" />{ui('Nhịp và âm')}
                  </button>
                </div>
                <p>{ui("Nghe và ghi âm ngay, không cần cài đặt AI.")}</p>
              </>
            )}
          </div>
          {[0, 3, 4, 6].includes(screen) && (
            <div className={screen === 0 ? 'speakingActions' : 'addSource'}>
              {screen === 0 && studioButton}
              {screen === 0 && topicPicker}
              <button className="bordered" aria-haspopup="dialog" title={ui("Thêm video YouTube")} onClick={openDialog('youtube')}>
                <svg width="20" height="15" viewBox="0 0 20 15" aria-hidden="true">
                  <rect x="0" y="0" width="20" height="15" rx="4" fill="#ed3542" />
                  <path d="M8 4l6 3.5L8 11Z" fill="white" />
                </svg>
                YouTube
              </button>
              {screen === 0 ? (
                <button className="bordered saved" aria-haspopup="dialog" onClick={openDialog('saved')}>
                  <Bookmark />
                  {ui("Câu đã lưu")}{saved.length > 0 && <b>{saved.length}</b>}
                </button>
              ) : (
                <button className="bordered importFilm" onClick={() => open('import')}>
                  <Clapperboard />
                  {ui("Thêm phim")}
                </button>
              )}
            </div>
          )}
          {screen === 7 && (
            <button className="bordered" onClick={() => go(0)}>
              <ArrowLeft /> {ui("Về Luyện nói")}
            </button>
          )}
          {chat && !roleplay && (
            <button className="bordered" onClick={() => open('history')}>
              <MessagesSquare />
              {ui("Lịch sử")}
            </button>
          )}
        </div>}
        {!inRoutine && screen === 0 && studioNotice}
        {!inRoutine && [1, 4, 8, 10].includes(screen) && !roleplay && studioEntry}
        <SourcePicker catalog={catalog} library={screen === 6} onChange={chooseSource}
          openLibrary={() => go(6)} />
        {playing.startsWith('loading:') && (
          <button className="loadingVoice" onClick={off}>
            <LoaderCircle className="spin" />
            {ui("Đang tạo giọng đọc · Hủy")}
          </button>
        )}
        {!inAdvanced && settings.pending && (
          <button className="pendingKeys" onClick={() => open('voice')}>
            {ui("Đã nạp tệp khóa trên máy · Xác nhận để dùng AI")}
          </button>
        )}
        {screen === 7 && quickStart}
        {!inAdvanced && homeState === 'returning' && !catalog.pending && (
          <ResumeBar {...{ active, topic, index, dueItems }} onRoutine={() => go(fiveMinuteScreen)}
            dueCount={cardsDue + sentencesDue + Number(routineDue) + dictationsDue}
            tomorrow={nextReviews} />
        )}
        {inAdvanced ? (
          <AdvancedPractice {...{ listen, off, playing, wordAudio, settings, micInUse }} onMicActive={reportAdvancedMic} />
        ) : catalog.pending && screen !== 6 && screen !== 8 && !inRoutine ? null : screen === 10 ? (
          <Songs key={session} {...{ listen, playing, off, openSong }} />
        ) : screen === 9 ? (
          <Flashcards {...{ listen, off, playing, rate }} />
        ) : chat && roleplay ? (
          <Roleplay
            key={session} initialView={roleplay} draft={dialogueDraft}
            {...{ Practice, settings, open, listen, off, playing, rate, setRate }}
            onRecord={recorded}
            onExit={() => { setDialogueDraft(null); role(false) }}
          />
        ) : screen === 8 || inRoutine ? (
          <Study key={session} catalogPending={catalog.pending}
            routine={inRoutine}
            sentencesDue={sentencesDue}
            onHome={() => go(0)}
            onReview={() => go(7)}
            onBrowse={() => go(8, id, 0, '#kho-bai-noi')}
            {...{ Practice, settings, open, listen, off, playing, rate, setRate }}
            onRecord={recorded}
          />
        ) : screen === 7 ? (
          <Review
            {...{ saved, listen, off, playing, rate, schedule, gradeSentence, now }}
            voice={settings.voice}
            onRemove={(id) => store((prev) => prev.filter((s) => s !== id))}
            onOpen={(k) => {
              go(0, sentences[k].slot, sentences[k].line)
            }}
          />
        ) : screen === 6 ? (
          <Library
            {...{ revision, open, openSong }}
            onDelete={(id) => {
              if (localMovie?.id === id) {
                setMovie(null)
                setPosition({ movie: 0, index: 0, offset: 0 })
              }
            }}
            onSentence={(t, n) => go(0, t, n)}
            onLaunch={launchTitle}
          />
        ) : screen === 5 ? (
          <Interview
            {...{ Practice, settings, open, listen, off, playing, rate, setRate }}
            onRecord={recorded}
          />
        ) : screen === 4 ? (
          <Dictation
            key={localMovie?.id ?? 'builtin'}
            {...{ localMovie, rate, setRate, results, saveResults, settings, open }}
            preferredSource={dictationSource === 'local' && !localMovie ? null : dictationSource}
            onSpeak={(movie, index) => {
              setPosition({
                movie,
                index,
                offset: movie === -1 && position.movie === -1 ? position.offset : 0,
              })
              go(3)
            }}
            offset={position.movie === -1 ? position.offset : 0}
            paused={!!dialog}
          />
        ) : screen === 3 ? (
          <Cinema
            onDictation={(slot) => {
              setDictationSource(slot < 0 ? 'local' : String(slot))
              go(4)
            }}
            paused={!!dialog}
            {...{
              localMovie,
              position,
              setPosition,
              settings,
              open,
              listen,
              off,
              playing,
              rate,
              setRate,
              Practice,
            }}
            onRecord={recorded}
          />
        ) : screen === 2 ? (
          <Progress sync={sync} stats={{ ...stats, done: stats.done.filter(k => Object.hasOwn(sentences, k)) }} onSelect={select} />
        ) : (
          <>
            {chat && topicPicker}
            <div className="grid">
              <Training
                homeState={homeState}
                completed={stats.done.length > 0}
                startRole={(view) => {
                  off()
                  role(view)
                  scrollToStart()
                }}
                key={screen + '-' + key + '-' + session}
                {...{ topic, id, index, chat, settings, open, rate, setRate, listen, off, playing, question }}
                onRecord={recorded}
                onNext={() => step(1)}
                onPrev={() => step(-1)}
                star={saved.includes(key)}
                save={() => flip(key)}
                history={turns.slice(0, index).map(({ question, answer }) => ({ question, answer }))}
                previousAnswer={chat ? turns[index]?.answer : undefined}
                onRespond={respond}
              />
              <aside>
                <section className="card choices">
                  <div className="row">
                    <h2>{ui("Chủ đề luyện tập")}</h2>
                    <button aria-haspopup="dialog" onClick={openDialog('topics')}>
                      {ui("Tất cả")}
                      <ChevronRight size={16} />
                    </button>
                  </div>
                  <TopicList active={id} onSelect={select} />
                  {topics.length > recordedTopics && (
                    <button className="bordered" aria-haspopup="dialog" onClick={openDialog('topics')}>
                      {ui('Xem {count} chủ đề mới', { count: topics.length - recordedTopics })}
                    </button>
                  )}
                </section>
                {!chat && quickStart}
                <section className="tip">
                  <h2>
                    <Lightbulb />
                    {chat ? ui("Mẹo hội thoại") : ui("Mẹo phát âm")}
                  </h2>
                  <p>
                    {(chat
                      ? ui('Thử trả lời bằng một câu đầy đủ. Dùng “Gợi ý trả lời” nếu bạn chưa biết bắt đầu từ đâu.')
                      : ui(tip)
                    )
                      .split(/(“[^”]+”)/g)
                      .map((s, i) => (i % 2 ? <strong key={i}>{s}</strong> : s))}
                  </p>
                </section>
              </aside>
            </div>
          </>
        )}
      </main>
      <footer className="siteFooter">
        <div className="wrap">
          <div className="siteFooterMain">
            <div>
              <div className="siteFooterBrand">
                <img width="28" height="28" src="/logo.svg" alt="" />
                <span>Speakly</span>
              </div>
              <p className="siteFooterQuote">
                {ui("Mỗi ngày một câu,")} <em>{ui("nói rõ hơn một chút.")}</em>
              </p>
              <p className="siteFooterNote">
                {ui("Luyện phát âm, hội thoại, nghe chép và phỏng vấn tiếng Anh. Tiến độ được lưu trên thiết bị theo mặc định.")}<span id="live-disclosure" />
              </p>
            </div>
            <div className="siteFooterCol">
              <span className="eyebrow">
                {ui("Quyền riêng tư & dữ liệu")}
              </span>
              <ul className="siteFooterList">
                <li>{ui("Bản ghi chỉ gửi tới AI khi bạn chọn chép lời hoặc nhận xét")}</li>
                <li>{ui("Khóa API bạn nhập sẽ được xóa khi tải lại trang.")}</li>
                <li>{ui("Thư viện phim và flashcard lưu trực tiếp trên trình duyệt")}</li>
              </ul>
            </div>
          </div>
          <div className="siteFooterBar">
            <span>{ui("Speakly · Luyện giao tiếp tiếng Anh")}</span>
            <a className="siteFooterAuthor" href="https://www.linkedin.com/in/nguyenquan3007/" target="_blank" rel="noopener noreferrer">
              {ui("Tác giả: {name}", { name: appAuthor })}
            </a>
            <span>{ui("Không theo dõi người dùng")}</span>
          </div>
        </div>
      </footer>
      <Guide screen={screen} {...{ settings, dialog, open }} getLearningState={guideLearningState}
        sourceVersion={catalog.data} openStudio={openStudioFromGuide} studioBlocked={micInUse}
        viewKey={[screen, id, index, session, roleplay, position.movie, position.index, position.offset].join(':')} />
      {error && (
        <button className="toast" onClick={() => warn('')}>
          {ui(error)}
          <X />
        </button>
      )}
      {libNotice && (
        <button className="toast" role="status" onClick={() => say('')}>
          {ui(libNotice)}
          <X />
        </button>
      )}
      {policyError && (
        <div className="toast" role="alert">
          {ui('Không lưu được lựa chọn dự phòng bản ghi. Đã tắt trong tab này. Kiểm tra bộ nhớ trình duyệt trước khi dùng lại.')}
          <button type="button" className="icon" aria-label={ui('Đóng')} onClick={() => setPolicyError(false)}><X /></button>
        </div>
      )}
      {dialog === 'batch' && (
        <Dialog title={ui("Nhập hàng loạt")} close={close}>
          <BatchImport close={close} onAdded={() => refresh((r) => r + 1)} />
        </Dialog>
      )}
      {dialog === 'import' && (
        <Dialog title={ui("Thêm phim của bạn")} close={close}>
          <FilmImport onImport={importSource} />
        </Dialog>
      )}
      {dialog === 'youtube' && (
        <Dialog title={ui("Thêm video YouTube")} close={close}>
          <YouTubeImport {...{ settings, config, AISettings }} onImport={importSource} />
        </Dialog>
      )}
      {(dialog === 'ai' || dialog === 'voice' || dialog === 'studio-ai') && (
        <Dialog title={ui("Cài đặt AI")} close={closeAI}>
          {managedSignIn && (
            <p><a className="bordered" target="_top" href="/signin-with-chatgpt?return_to=/">
              {ui("Đăng nhập bằng ChatGPT")}
            </a> {ui("để dùng AI của bản thử (chỉ chủ site).")}</p>
          )}
          {disabledAI && (location.hostname.endsWith('.chatgpt.site') ||
            ['http://127.0.0.1:4174', 'http://127.0.0.1:4184'].includes(location.origin)) && (
            <button className="bordered" onClick={() => { toggleAI(false); closeAI() }}>
              {ui("Bật lại AI từ cấu hình máy chủ")}
            </button>
          )}
          <AISettings
            voiceOnly={dialog === 'voice'}
            settings={settings}
            save={(s) => {
              config(s)
              closeAI()
            }}
          />
        </Dialog>
      )}
      {dialog === 'sound-drills' && (
        <Dialog title={ui('Trọng âm, âm cuối và nối âm')} close={() => { off(); close() }}>
          <SoundDrills {...{ listen, off, playing, wordAudio }} />
        </Dialog>
      )}
      {dialog === 'word-traps' && (
        <Dialog title={ui('Từ dễ phát âm nhầm')} close={() => { off(); close() }}>
          <WordTraps {...{ listen, off, playing, wordAudio, markMic }} />
        </Dialog>
      )}
      {dialog === 'ipa' && (
        <Dialog title={ui('Luyện phát âm IPA')} close={() => { off(); close() }}>
          <IpaPractice {...{ listen, off, playing, wordAudio }} />
        </Dialog>
      )}
      {dialog === 'studio' && (
        <Dialog title={ui('Tạo bài luyện với AI')} close={() => { studioDraft.current = null; off(); close() }}>
          <Studio key={studioDraftRevision} {...{ settings, listen, off, playing }}
            sendCompatible={compatibleRequest}
            draft={studioDraft}
            openSettings={() => open('studio-ai')}
            openDialogue={() => { studioDraft.current = null; go(1); role('create'); scrollToStart() }}
          />
        </Dialog>
      )}
      {dialog === 'topics' && (
        <Dialog title={ui("Tất cả chủ đề")} close={close}>
          <TopicList all active={id} onSelect={select} />
        </Dialog>
      )}
      {dialog === 'saved' && (
        <Dialog title={ui("Câu đã lưu")} close={close}>
          {bookmarks.length > saved.length && (
            <p>{ui('{count} câu đã lưu thuộc các bài chưa tải từ máy chủ Speakly.', { count: bookmarks.length - saved.length })}</p>
          )}
          {saved.length ? (
            saved.map((k) => {
              const { slot: i, line: j } = sentences[k]
              return (
                <div className="book" key={k}>
                  <button onClick={() => go(0, i, j)}>
                    {topics[i].lines[j][0]}
                    <small>
                      {ui(topics[i].name)} {ui("· Câu")} {j + 1}
                    </small>
                  </button>
                  <button className="icon" aria-label={ui("Bỏ lưu")} onClick={() => flip(k)}>
                    <Bookmark fill="currentColor" />
                  </button>
                </div>
              )
            })
          ) : bookmarks.length ? null : (
            <div className="empty">
              <Bookmark />
              {ui("Chưa có câu nào được lưu.")}<p>{ui("Nhấn “Lưu câu” để ôn lại những câu bạn thích.")}</p>
            </div>
          )}
        </Dialog>
      )}
      {dialog === 'history' && (
        <Dialog title={ui("Hội thoại hiện tại")} close={close}>
          {turns.length ? (
            turns.map((t, i) => (
              <div className="book" key={i}>
                <div>
                  {t.question}
                  <small>{t.answer || ui("Chưa có bản chép lời")}</small>
                </div>
              </div>
            ))
          ) : (
            <p>{ui("Chưa có lượt nào hoàn tất. Nhấn “Lượt tiếp” để lưu lời thoại trong buổi tập này.")}</p>
          )}
        </Dialog>
      )}
      {dialog === 'restart' && (
        <Dialog title={ui("Luyện lại hội thoại?")} close={close}>
          <p>{ui("Lời thoại trong buổi tập này sẽ được xóa.")}</p>
          <div className="row">
            <button onClick={close}>{ui("Hủy")}</button>
            <button className="primary" onClick={() => go(1)}>
              {ui("Làm lại")}
            </button>
          </div>
        </Dialog>
      )}
      {dialog === 'finish' && (
        <Dialog title={ui("Kết thúc bài luyện")} close={close}>
          <div className="empty">
            <Trophy />
            {ui(topic.name)}
            <p>
              {chat
                ? ui("Bạn đã đến cuối hội thoại.")
                : ui('Bạn đã ghi âm {count}/{total} câu trong chủ đề này.', { count, total: topic.lines.length })}
            </p>
          </div>
          <div className="row">
            <button onClick={() => go(screen)}>
              <RotateCcw />
              {ui("Luyện lại")}
            </button>
            <button className="primary" onClick={() => go(screen, (id + 1) % topics.length)}>
              {ui("Chủ đề tiếp")}
              <ArrowRight />
            </button>
          </div>
        </Dialog>
      )}
    </Curriculum.Provider>
    </MicActivity.Provider>
  )
}
// Preview fixtures are unavailable on hosted production builds, and restricted
// to local development so they cannot touch account-synced progress.
if (import.meta.env.DEV && ['localhost', '127.0.0.1', '[::1]'].includes(location.hostname)) {
  try { applyNewcomerPreview(localStorage, location.search) } catch { /* Browsing policy may block storage. */ }
}
createRoot(document.getElementById('root')).render(<UiLanguageProvider><App /></UiLanguageProvider>)
