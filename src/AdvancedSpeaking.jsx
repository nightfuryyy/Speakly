import React, { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { Clock3, Headphones, Mic, Square, Volume2 } from 'lucide-react'
import { record } from './audio.js'
import { Select } from './Select.jsx'
import { useUiLanguage } from './UiLanguage.jsx'
import { clockText, elapsedSeconds, gapScenes, retellTimes, storyPairs } from './advanced-speaking-data.js'
import './advanced-speaking.css'

// One recorder/timer per exercise. A pending permission request, timer or voice
// from an old round must never populate a later round or keep its mic open.
function useTakes({ t, listen, off, playing, onMicActive }) {
  const active = useRef(null)
  const urls = useRef(new Map())
  const [takes, setTakes] = useState({})
  const [phase, setPhase] = useState('idle')
  const [left, setLeft] = useState(0)
  const [error, setError] = useState('')
  const busy = phase !== 'idle'

  function release() {
    const run = active.current
    if (!run) return
    active.current = null
    clearInterval(run.timer)
    run.controller?.abort()
    run.releaseMic?.()
  }
  function cancel() {
    release()
    setPhase('idle')
  }
  function quiet() {
    off()
    setError('')
  }
  const interrupt = useEffectEvent(() => {
    off()
    if (active.current) {
      cancel()
      setError(t('Đã hủy lượt đang chạy khi bạn rời trang. Hãy thử lại.', 'The round stopped when you left this page. Try again.'))
    }
  })
  useLayoutEffect(() => {
    const hide = () => { if (document.hidden) interrupt() }
    const leave = () => interrupt()
    document.addEventListener('visibilitychange', hide)
    window.addEventListener('pagehide', leave)
    return () => {
      document.removeEventListener('visibilitychange', hide)
      window.removeEventListener('pagehide', leave)
      release()
      off()
      urls.current.forEach(url => URL.revokeObjectURL(url))
      urls.current.clear()
    }
  }, [])
  const stalled = useEffectEvent(() => {
    off()
    setError(t('Không phát được giọng máy. Bạn vẫn có thể đọc lời thoại.', 'Device voice unavailable. You can still read the dialogue.'))
  })
  useEffect(() => {
    if (playing !== 'gap:partner') return
    const timer = setTimeout(() => stalled(), 18000)
    return () => clearTimeout(timer)
  }, [playing])

  async function start(id, limit, mic) {
    if (active.current || document.hidden) return
    quiet()
    const run = {}
    active.current = run
    setLeft(limit)
    const elapsed = () => elapsedSeconds(run.start, performance.now(), limit)
    function complete(blob) {
      if (active.current !== run) return
      cancel()
      if (mic && !blob) {
        setError(t('Chưa thu được giọng nói. Kiểm tra micrô rồi thử lại.', 'No speech captured. Check your microphone and try again.'))
        return
      }
      if (!mic && !elapsed()) {
        setError(t('Hãy nói ít nhất một giây trước khi kết thúc.', 'Speak for at least a second before finishing.'))
        return
      }
      if (urls.current.has(id)) URL.revokeObjectURL(urls.current.get(id))
      const url = blob ? URL.createObjectURL(blob) : null
      if (url) urls.current.set(id, url)
      else urls.current.delete(id)
      const take = { url, seconds: Math.max(1, elapsed()), checks: [] }
      setTakes(old => ({ ...old, [id]: take }))
    }
    if (mic) {
      run.controller = new AbortController()
      run.releaseMic = () => onMicActive?.(false)
      onMicActive?.(true)
      setPhase('request')
      try {
        run.finish = await record(run.controller.signal, () => {}, complete, limit)
      } catch {
        if (active.current !== run) return
        cancel()
        setError(t('Không mở được micrô. Kiểm tra quyền ghi âm hoặc luyện không dùng micrô.',
          'Microphone unavailable. Check recording permission or practise without a microphone.'))
        return
      }
      if (active.current !== run) return
    } else run.finish = () => complete(null)

    // Begin only after permission and capture are ready. Read the monotonic
    // clock instead of counting ticks so busy devices do not drift.
    run.start = performance.now()
    setPhase(mic ? 'record' : 'timer')
    run.timer = setInterval(() => {
      if (active.current !== run) return
      const remaining = limit - elapsed()
      setLeft(remaining)
      if (!remaining) run.finish()
    }, 200)
  }

  function replay(id) {
    setError('')
    listen('advanced:take:' + id, '', takes[id].url, 1, false, {
      voice: 'device',
      onFailure: () => setError(t('Không phát được bản thu. Thử ghi lại.', 'Unable to replay. Try recording again.')),
    })
  }
  function hearPartner(message) {
    if (playing === 'gap:partner') return quiet()
    quiet()
    const deviceVoice = window.speechSynthesis?.getVoices?.().find(v => v.localService && /^en([-_]|$)/i.test(v.lang))
    const onFailure = () => setError(t('Không có giọng tiếng Anh trên máy. Bạn vẫn có thể đọc lời thoại.',
      'No local English voice available. You can still read the dialogue.'))
    if (!deviceVoice) return onFailure()
    listen('gap:partner', message, null, 1, false, { voice: 'device', deviceVoice, onFailure })
  }
  function mark(id, point) {
    setTakes(old => {
      const take = old[id]
      const checks = [...take.checks]
      checks[point] = !checks[point]
      return { ...old, [id]: { ...take, checks } }
    })
  }
  return { busy, phase, left, takes, mark, start, finish: () => active.current?.finish?.(), cancel,
    quiet, error, replay, hearPartner, playing, t }
}

function Recorder({ audio, id, limit, timed = false }) {
  const { t, phase, left, busy, takes, start, cancel, finish, error } = audio
  const active = phase === 'record' || phase === 'timer'
  const controls = useRef(null)
  const previous = useRef(phase)
  useLayoutEffect(() => {
    if (previous.current !== phase && !document.hidden) {
      // Starting a round collapses its setup. Keep the live controls and
      // speaking cues in view, and keyboard focus on a working button.
      const button = controls.current?.querySelector('button')
      button?.focus({ preventScroll: true })
      button?.scrollIntoView({ block: 'center' })
    }
    previous.current = phase
  }, [phase])
  return (
    <div className="advRecord">
      {(busy || timed) && (
        <div className="advClock">
          <span>{phase === 'request' ? t('Chờ quyền micrô', 'Waiting for mic access')
            : phase === 'record' ? t('Đang ghi', 'Recording')
            : phase === 'timer' ? t('Đang bấm giờ', 'Timer running') : t('Thời lượng', 'Time limit')}</span>
          <strong role="timer">{clockText(active ? left : limit)}</strong>
        </div>
      )}
      {active && <progress max={limit} value={limit - left} aria-label={t('Thời gian đã nói', 'Elapsed time')} />}
      <div className="advSpeakButtons" ref={controls}>
        {!busy && <button type="button" className={timed && !takes[id] ? 'primary' : 'bordered'}
          onClick={() => start(id, limit, true)}>
          <Mic /> {takes[id]?.url ? t('Ghi lại', 'Record again') : t('Ghi âm', 'Record')}
        </button>}
        {!busy && timed && <button type="button" className="bordered" onClick={() => start(id, limit, false)}>
          <Clock3 /> {takes[id]?.url ? t('Thay bản thu bằng lượt bấm giờ', 'Replace take with timer only') : t('Chỉ bấm giờ', 'Timer only')}
        </button>}
        {active && <button type="button" className="primary" onClick={finish}>
          <Square /> {phase === 'record' ? t('Dừng ghi', 'Stop recording') : t('Kết thúc lượt', 'Finish round')}
        </button>}
        {busy && <button type="button" className="bordered" onClick={cancel}>
          {phase === 'request' ? t('Hủy yêu cầu micrô', 'Cancel microphone request') : t('Hủy lượt', 'Cancel round')}
        </button>}
        {!timed && takes[id]?.url && <Replay audio={audio} id={id} />}
      </div>
      {error && <p role="alert">{error}</p>}
    </div>
  )
}

function Replay({ audio, id, label }) {
  const { t, playing, busy, replay } = audio
  const stop = playing === 'advanced:take:' + id
  return (
    <button type="button" className="bordered" disabled={busy} onClick={() => replay(id)}>
      {stop ? <Square /> : <Headphones />}
      {stop ? t('Dừng phát', 'Stop playback') : label || t('Nghe bản thu', 'Play recording')}
    </button>
  )
}

function useStepFocus(step) {
  const heading = useRef(null)
  const previous = useRef(step)
  useLayoutEffect(() => {
    if (previous.current !== step) heading.current?.focus()
    previous.current = step
  }, [step])
  return heading
}

function Retell({ audio, reset, initial }) {
  const { t, takes, busy } = audio
  const [story, setStory] = useState(initial % storyPairs.length)
  const [mode, setMode] = useState('standard')
  const [notes, setNotes] = useState(['', '', ''])
  const [index, setIndex] = useState(0)
  const times = retellTimes[mode]
  const transfer = index === times.length
  const limit = transfer ? times.at(-1) : times[index]
  const subject = storyPairs[story][transfer ? 1 : 0]
  const heading = useStepFocus(index)
  const take = takes[index]
  const editable = !busy && !takes[0]
  const label = i => i === times.length ? t('Chủ đề mới', 'New topic') : t('Lượt ', 'Round ') + (i + 1)

  function next() {
    audio.quiet()
    setIndex(index + 1)
  }
  return (
    <>
      {editable && (
        <div className="advStorySetup">
          <label>{t('Chủ đề', 'Topic')}
            <Select value={story} onChange={e => {
              audio.quiet()
              setStory(Number(e.target.value))
              setNotes(['', '', ''])
            }}>
              {storyPairs.map(([item], i) => <option key={i} value={i}>{t(...item.title)}</option>)}
            </Select>
          </label>
          <label>{t('Nhịp luyện', 'Pace')}
            <Select value={mode} onChange={e => setMode(e.target.value)}>
              <option value="standard">{t('4, 3 rồi 2 phút', '4, 3 then 2 minutes')}</option>
              <option value="gentle">{t('Nhẹ nhàng: 2 × 30 giây', 'Gentle: 2 × 30 seconds')}</option>
            </Select>
          </label>
        </div>
      )}
      <div className="advSpeakPrompt">
        <strong ref={heading} tabIndex={-1}>{label(index)}{!transfer && '/' + times.length} · {t(...subject.title)}</strong>
        <p lang="en">{subject.prompt}</p>
        <small>{transfer ? t('Thử kể một lần với đề mới, không dùng lại ghi chú.', 'Try the new story once without your old notes.')
          : mode === 'standard' ? t('Giữ đủ ba ý qua mỗi lượt. Bỏ chi tiết thừa thay vì cố nói nhanh.', 'Keep all three ideas. Cut extra details rather than speaking faster.')
          : t('Kể hai lần, mỗi lần 30 giây. Lần hai nói rõ hơn, không cần nhanh hơn.', 'Tell it twice for 30 seconds each. Aim for clarity, not speed.')}</small>
      </div>

      {editable && <small>{t('Ghi tối đa ba ý ngắn nếu cần. Sau các lượt kể, bạn sẽ thử một đề mới.', 'Add up to three optional notes. After these rounds, try a fresh topic.')}</small>}
      {take && !busy && <strong>{t('Tự kiểm tra: bạn đã nói được ý nào?', 'Self-check: which points did you cover?')}</strong>}
      <ol className="advOutline">
        {subject.points.map((point, i) => (
          <li key={i}>
            {take && !busy ? (
              <label>
                <input type="checkbox" checked={!!take.checks[i]} onChange={() => audio.mark(index, i)} />
                <span lang="en">{point}</span>
              </label>
            ) : <span lang="en">{point}</span>}
            {editable ? (
              <input type="text" maxLength={80} value={notes[i]} placeholder={t('Từ khóa (không bắt buộc)', 'Optional keywords')}
                aria-label={t('Ghi chú ý ', 'Note for point ') + (i + 1)} onChange={e => {
                  const next = [...notes]
                  next[i] = e.target.value
                  setNotes(next)
                }} />
            ) : !transfer && notes[i].trim() && <small>{notes[i]}</small>}
          </li>
        ))}
      </ol>
      <Recorder audio={audio} id={index} limit={limit} timed />
      {Object.keys(takes).length > 0 && (
        <div className="advSpeakReview">
          {Object.entries(takes).map(([key, entry]) => {
            const i = Number(key)
            return (
              <div key={i}>
                <span>{label(i)} · {clockText(entry.seconds)} · {entry.checks.filter(Boolean).length}/3 {t('ý tự đánh dấu', 'points checked')}</span>
                {entry.url ? <Replay audio={audio} id={i} label={t('Nghe ', 'Play ') + label(i).toLowerCase()} /> :
                  <small>{t('Không ghi âm', 'Not recorded')}</small>}
              </div>
            )
          })}
          {index > 0 && <small>{t('So với lượt đầu, bạn còn đủ ý và ít ngập ngừng hơn không?', 'Compared with your first attempt, did you keep the ideas with fewer pauses?')}</small>}
        </div>
      )}
      {take && !busy && !transfer && (
        <button type="button" className="primary" onClick={next}>
          {index + 1 === times.length ? t('Thử chủ đề mới', 'Try a new topic') :
            t('Kể lại trong ', 'Retell in ') + clockText(times[index + 1])}
        </button>
      )}
      {take && !busy && transfer && <p className="advSpeakSuccess" role="status">
        {t('Đã thử đề mới. Bạn muốn giữ lại cách mở đầu hay kết thúc nào cho lần sau?', 'Fresh topic complete. Which opening or ending would you use again?')}
      </p>}
      {!editable && !busy && <button type="button" className="bordered" onClick={() => reset(story + 1)}>
        {t('Xóa các lượt và chọn đề khác', 'Clear rounds and choose another topic')}
      </button>}
    </>
  )
}

function InformationGap({ audio, initial, reset }) {
  const { t, busy, takes, quiet, playing, hearPartner } = audio
  const [scene, setScene] = useState(initial % gapScenes.length)
  const [role, setRole] = useState(0)
  const [step, setStep] = useState(0)
  const [open, setOpen] = useState(false)
  const [miss, setMiss] = useState(null)
  const partnerCard = useStepFocus(role + ':' + step + ':' + (miss?.line || ''))
  const scenario = gapScenes[scene]
  const round = scenario.rounds[role]
  const stages = [round.ask, round.plan, round.confirm]
  const labels = [t('Hỏi để tìm thông tin còn thiếu', 'Ask for the missing detail'),
    t('Đề xuất phương án hợp cả hai', 'Propose a plan that works for both'),
    t('Nhắc lại thỏa thuận để xác nhận', 'Confirm the exact agreement')]
  const path = stages.slice(0, step).map(choices => choices.find(choice => choice.advances))
  const done = step === stages.length
  const takeId = role * stages.length + step
  const partner = miss?.reply || path.at(-1)?.reply || round.opening
  const editable = !busy && !step && !role && !takes[0]

  useEffect(() => { window.speechSynthesis?.getVoices?.() }, [])

  function choose(option) {
    quiet()
    if (!option.advances) return setMiss(option)
    setStep(step + 1)
    setMiss(null)
    setOpen(false)
  }

  function swap() {
    quiet()
    setRole(1)
    setStep(0)
  }

  return (
    <>
      {editable && (
        <label>{t('Tình huống', 'Scenario')}
          <Select value={scene} onChange={e => {
            quiet()
            setScene(Number(e.target.value))
            setOpen(false)
            setMiss(null)
          }}>
            {gapScenes.map((item, i) => <option key={i} value={i}>{t(...item.title)}</option>)}
          </Select>
        </label>
      )}
      <div className="advSpeakPrompt">
        <strong>{t(...scenario.title)} · {role ? t('Đổi vai', 'Roles reversed') : t('Vai đầu', 'First role')}</strong>
        <p>{t(...round.brief)}</p>
        {path.length > 0 && path[0].reply !== partner && <span lang="en">{path[0].reply}</span>}
        {path.length > 1 && <span lang="en">{path[1].line}</span>}
      </div>
      <div className="advPartner" ref={partnerCard} tabIndex={-1}>
        <span>{t('Người đối thoại', 'Partner')}</span>
        <p aria-live="polite" lang="en">{partner}</p>
        <button type="button" className="bordered" disabled={busy} onClick={() => hearPartner(partner)}>
          {playing === 'gap:partner' ? <Square /> : <Volume2 />}
          {playing === 'gap:partner' ? t('Dừng phát', 'Stop playback') : t('Nghe người đối thoại', 'Hear partner')}
        </button>
      </div>
      <strong className={done ? 'advSpeakSuccess' : ''}>
        {done ? t('Hai bên đã thống nhất.', 'Agreement confirmed.') : (step + 1) + '/3 · ' + labels[step]}
      </strong>
      {!done ? (
        <>
          <small>{t('Nói trước, rồi chọn câu gần với ý bạn. Người đối thoại trả lời theo lựa chọn, không theo bản thu.',
            'Speak first, then choose the closest line. Your partner responds to the choice, not the recording.')}</small>
          <Recorder audio={audio} id={takeId} limit={45} />
          {miss && <p role="status" className="advRetry">
            {t('Chưa khớp. Đọc phản hồi và thử lại.', 'Not quite. Read the reply and try again.')}
          </p>}
          {!open && !takes[takeId] ?
            <button type="button" className="primary" disabled={busy} onClick={() => setOpen(true)}>
              {t('Mở các câu để chọn', 'Show response choices')}
            </button> :
            <div className="advResponses">
              {stages[step].map(option => (
                <button type="button" className="bordered" lang="en" key={option.line} disabled={busy}
                  onClick={() => choose(option)}>{option.line}</button>
              ))}
            </div>}
        </>
      ) : (
        <>
          {audio.error && <p role="alert">{audio.error}</p>}
          <div className="advSpeakReview">
            {path.map((option, i) => {
              const id = role * stages.length + i
              return (
                <div key={id}>
                  <span lang="en">{option.line}</span>
                  {takes[id]?.url && <Replay audio={audio} id={id} label={t('Nghe lượt ', 'Play turn ') + (i + 1)} />}
                </div>
              )
            })}
          </div>
          {!role && <button type="button" className="primary" onClick={swap}>
            {t('Đổi vai với điều kiện mới', 'Swap roles with a new constraint')}
          </button>}
        </>
      )}
      {!busy && (!editable || open) && <button type="button" className="bordered" onClick={() => reset(scene + 1)}>
        {t('Xóa các lượt và chọn tình huống khác', 'Clear turns and choose another scenario')}
      </button>}
    </>
  )
}

function SpeakingSession({ kind, initial, reset, ...props }) {
  const language = useUiLanguage()
  const t = (vi, en) => language === 'en' ? en : vi
  const audio = useTakes({ ...props, t })
  const Drill = kind === 'retell-432' ? Retell : InformationGap
  return (
    <div className="advSpeaking">
      <small>{t('Ghi âm tùy chọn để tự nghe, không chấm điểm. Bản thu ở trên máy và tự xóa khi rời bài.',
        'Optional local recording for self-review, not scoring. Recordings are cleared when you leave.')}</small>
      <Drill {...{ audio, reset, initial }} />
    </div>
  )
}

export function AdvancedSpeaking({ kind, listen, off, playing, onMicActive }) {
  const [session, setSession] = useState({ id: 0, initial: 0 })
  return <SpeakingSession key={kind + ':' + session.id} initial={session.initial}
    reset={initial => setSession(previous => ({ initial, id: previous.id + 1 }))}
    {...{ kind, listen, off, playing, onMicActive }} />
}
