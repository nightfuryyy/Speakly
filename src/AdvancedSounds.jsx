import React, { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { Headphones, Mic, Square, Volume2 } from 'lucide-react'
import { record } from './audio.js'
import { localUsVoice } from './ipaPractice.js'
import { pronunciationCue } from './pronunciation-feedback.js'
import { Select } from './Select.jsx'
import { useUiLanguage, useUiText } from './UiLanguage.jsx'
import { echoLessons, echoStep, recordedContrast, soundLessons } from './advanced-sounds-data.js'
import './advanced-sounds.css'

export function AdvancedSounds({ kind, listen, off, playing, wordAudio, onMicActive }) {
  const lang = useUiLanguage()
  const t = (vi, en) => lang === 'en' ? en : vi
  const pair = kind === 'sound-transfer'
  const lessons = pair ? soundLessons : echoLessons
  const [lesson, choose] = useState(lessons[0])
  const [step, setStep] = useState(0)
  const [correct, setCorrect] = useState(0)
  const heading = useRef(null)
  const fallback = pair ? recordedContrast : echoLessons.find(item => item.audio)
  const count = pair ? lesson.rounds.length : lesson.chunks.length + 2
  function select(next) {
    choose(next)
    setStep(0)
    setCorrect(0)
  }
  function advance(success) {
    if (step + 1 === count) select(lesson)
    else {
      setStep(step + 1)
      if (success) setCorrect(correct + 1)
    }
    heading.current.focus()
  }
  const label = pair ? t('Cặp âm', 'Sound contrast') : t('Tình huống', 'Situation')
  const name = item => pair
    ? '/' + item.phones.join('/ · /') + '/   ' + item.rounds[0].words.join(' / ')
    : t(...item.title)
  return (
    <div className="advSounds">
      <div className="asPicker">
        <strong ref={heading} tabIndex={-1}>{label}</strong>
        <Select aria-label={label} value={lesson.id} onChange={e => select(lessons.find(x => x.id === e.target.value))}>
          {lessons.map(item => <option key={item.id} value={item.id}>
            {name(item)}{item === fallback ? ' · MP3' : ''}
          </option>)}
        </Select>
      </div>
      <PracticeStep key={lesson.id + ':' + step} {...{ lesson, pair, step, count, correct, advance, t, lang, listen, off, playing, wordAudio, onMicActive }}
        fallback={name(fallback)} useFallback={() => { select(fallback); heading.current.focus() }} />
    </div>
  )
}

// Each step owns one microphone session and one object URL, never app state.
// Aborting also stops a stream whose permission dialog resolves after leaving.
function useLocalAudio({ listen, off, playing, onMicActive, seconds }) {
  const [error, setError] = useState('')
  const [take, setTake] = useState('')
  const [phase, setPhase] = useState('idle')
  const session = useRef(null)
  const speaker = useRef(null)
  const busy = phase !== 'idle'
  useEffect(() => { window.speechSynthesis?.getVoices?.() }, [])
  useEffect(() => () => { if (take) URL.revokeObjectURL(take) }, [take])
  function cancel() {
    off()
    if (!session.current) return
    const previous = session.current
    session.current = null
    previous.controller.abort()
    previous.report?.(false)
    setPhase('idle')
  }
  useLayoutEffect(() => () => cancel(), [])
  const hide = useEffectEvent(() => {
    if (session.current) setError('hidden')
    cancel()
  })
  useEffect(() => {
    const check = () => { if (document.hidden) hide() }
    const pageHide = () => hide()
    document.addEventListener('visibilitychange', check)
    window.addEventListener('pagehide', pageHide)
    return () => {
      document.removeEventListener('visibilitychange', check)
      window.removeEventListener('pagehide', pageHide)
    }
  }, [])
  function fail(reason) {
    cancel()
    setError(reason)
  }
  const stalled = useEffectEvent(() => fail('timeout'))
  useEffect(() => {
    if (!playing.startsWith('as:')) return
    const timer = setTimeout(stalled, playing === 'as:compare' ? 42000 : 22000)
    return () => clearTimeout(timer)
  }, [playing])
  function play(id, text, url, onComplete) {
    setError('')
    // Pin one local speaker for *both* choices and the blind replay. Never
    // mix an individual bundled word with TTS or speak a learner's audio.
    if (!url && !speaker.current) {
      speaker.current = localUsVoice(window.speechSynthesis?.getVoices?.() || [])
      if (!speaker.current) return fail('voice')
    }
    listen('as:' + id, text, url, 1, false, {
      voice: 'device',
      deviceVoice: speaker.current,
      after: id === 'compare' ? take : null,
      onComplete,
      onFailure: () => fail(id === 'mine' ? 'mine' : url ? 'file' : 'voice'),
    })
  }
  async function start(withModel) {
    if (session.current || document.hidden) return
    off()
    setError('')
    const active = { controller: new AbortController(), report: onMicActive }
    session.current = active
    active.report?.(true)
    setPhase('waiting')
    try {
      active.finish = await record(active.controller.signal, () => {}, blob => {
        if (session.current !== active) return
        cancel()
        if (blob) setTake(URL.createObjectURL(blob))
        else setError('quiet')
      }, seconds)
      if (session.current !== active) return
      setPhase('recording')
      withModel?.()
    } catch (err) {
      if (session.current === active) fail(err.message || 'mic')
    }
  }
  return { error, take, phase, busy, play, start, cancel, finish: () => session.current?.finish?.() }
}

function PracticeStep({ lesson, pair, step, count, correct, advance, t, lang, wordAudio, playing, fallback, useFallback, ...audio }) {
  const ui = useUiText()
  const [heard, setHeard] = useState(false)
  const [choice, setChoice] = useState(null)
  const [target] = useState(() => pair ? Math.floor(Math.random() * 2) : null)
  const [checked, setChecked] = useState(false)
  const previousMic = useRef(false)
  const feedback = useRef(null)
  const focus = useRef(null)
  const notice = useRef(null)
  const frame = pair && lesson.rounds[step]
  const line = pair ? null : echoStep(lesson, step)
  const solo = line?.mode === 'solo'
  const shadow = line?.mode === 'shadow'
  const answered = choice !== null
  const success = answered && choice === target
  const text = pair ? frame.words[target] : line.text
  const bundled = pair ? frame.words.every(wordAudio) : !!line.url
  const url = pair ? (bundled ? wordAudio(text) : null) : line.url
  const seconds = pair ? 6 : shadow ? 20 : 12
  const { error, take, phase, busy, play, start, finish, cancel } = useLocalAudio({ ...audio, playing, seconds })
  const ready = pair ? answered : heard || solo
  const listen = () => play('model', text, url, () => setHeard(true))
  const canContinue = ready || shadow
  const source = bundled ? t('Bản thu có sẵn', 'Bundled recording') : t('Giọng thiết bị · Anh Mỹ', 'Device voice · US English')
  const title = pair ? (step ? t('Thử với cặp từ mới', 'Try a new word pair') : t('Bạn nghe thấy từ nào?', 'Which word did you hear?'))
    : solo ? t('Tự nói câu mới', 'Try a new sentence') : shadow ? t('Nhại đuổi · Tùy chọn', 'Shadowing · Optional')
    : t('Nhắc lại cụm ', 'Echo chunk ') + (step + 1) + '/' + lesson.chunks.length
  const errors = {
    voice: t('Không phát được giọng Anh Mỹ. Cài giọng trên thiết bị hoặc dùng bài có bản thu.', 'No local US voice could play. Install one or try the recorded lesson.'),
    file: t('Không phát được bản mẫu. Hãy thử lại.', 'Could not play the sample. Try again.'),
    quiet: ui('Chưa nghe rõ giọng bạn. Hãy nói gần micrô hơn và thử lại.'),
    hidden: ui('Đã dừng micrô khi trang bị ẩn. Hãy thử thu lại.'),
    mine: t('Không phát được bản thu. Hãy ghi lại.', 'Could not play your recording. Try recording again.'),
    timeout: t('Phát âm thanh mất quá lâu. Hãy thử lại.', 'Playback took too long. Try again.'),
    mic: ui('Không mở được micrô. Kiểm tra thiết bị thu âm.'),
  }
  useLayoutEffect(() => {
    if (error) notice.current?.scrollIntoView({ block: 'nearest' })
  }, [error])
  useLayoutEffect(() => {
    if (busy || previousMic.current) focus.current?.focus()
    else if (answered) feedback.current?.focus()
    previousMic.current = busy
  }, [answered, phase])
  const stop = t('Dừng phát', 'Stop playback')
  return (
    <>
      <div className="asHeading">
        <h3>{title}</h3>
        <small>{t('Bước', 'Step')} {step + 1}/{count}</small>
      </div>
      {!pair ? <EchoText {...{ line, t, solo, shadow }} /> : step > 0 &&
        <p>{t('Vẫn hai âm đó, nhưng trong từ khác. Nghe rồi chọn từ.', 'Same sounds, different words. Listen before choosing.')}</p>}
      {!solo && <div className="asActions">
        <button type="button" className="primary" disabled={busy} onClick={listen}>
          <Headphones aria-hidden="true" size={18} />
          {playing === 'as:model' ? stop : shadow ? t('Nghe liền mạch', 'Play continuously')
            : pair ? heard ? t('Nghe lại từ', 'Replay word') : t('Nghe từ', 'Play word')
            : heard ? t('Nghe lại cụm', 'Replay chunk') : t('Nghe cụm', 'Play chunk')}
        </button>
        <small>{source} · 1×</small>
      </div>}
      {pair && !answered && <div className="asAnswers">
        {frame.words.map((word, i) => <button type="button" className="bordered" lang="en" key={word} disabled={!heard}
          onClick={() => { cancel(); setChoice(i) }}>{word}</button>)}
      </div>}
      {pair && answered && <>
        <div className="asAnswer" data-correct={success} role="status" ref={feedback} tabIndex={-1}>
          <strong>{success ? t('Đúng rồi!', 'Correct!') : t('Chưa đúng.', 'Not quite.')}</strong>{' '}
          <span>{t('Từ vừa nghe:', 'You heard:')} <b lang="en">{text}</b>.</span>
          <small>{t('Nghe đúng', 'Listening')}: {correct + Number(success)}/{step + 1}</small>
        </div>
        <div className="asAnswers">
          {frame.words.map((word, i) => <button type="button" className="bordered" key={word} disabled={busy}
            onClick={() => play('side' + i, word, bundled ? wordAudio(word) : null)}>
            {playing === 'as:side' + i ? <><Square size={16} aria-hidden="true" /><span className="srOnly">{stop}</span></>
              : <Volume2 size={16} aria-hidden="true" />}
            <span lang="en">{word}</span>
            <span lang="en-fonipa">/{frame.before}<b>{lesson.phones[i]}</b>{frame.after}/</span>
          </button>)}
        </div>
        <p><strong>{t('Nói thử', 'Say')} <span lang="en">{text}</span> · /{lesson.phones[target]}/</strong>{' '}
          {pronunciationCue(lesson.phones[target], lang)}</p>
      </>}
      {ready && <div className="asRecord">
        {busy ? <>
          <p role="status">{phase === 'waiting' ? t('Đang chờ quyền dùng micrô…', 'Waiting for microphone access…')
            : t('Đang ghi âm · Tối đa ', 'Recording · Up to ') + seconds + 's'}</p>
          <div className="asActions">
            {phase === 'recording' && <button type="button" ref={focus} className="primary" onClick={finish}>
              <Square size={16} aria-hidden="true" />{t('Dừng ghi', 'Stop recording')}
            </button>}
            <button type="button" ref={phase === 'waiting' ? focus : null} className="bordered" onClick={cancel}>{t('Hủy ghi âm', 'Cancel recording')}</button>
          </div>
        </> : <div className="asActions">
          <button type="button" ref={focus} className="bordered" onClick={() => start(shadow ? () => play('track', text, url) : null)}>
            <Mic size={17} aria-hidden="true" />
            {shadow ? t('Ghi âm và nhại đuổi', 'Record while shadowing') : take ? t('Ghi lại', 'Record again') : t('Ghi âm', 'Record')}
          </button>
          {take && <>
            <button type="button" className="bordered" onClick={() => play('mine', '', take)}>
              {playing === 'as:mine' ? stop : t('Nghe bản thu', 'Play my recording')}
            </button>
            {!solo && <button type="button" className="bordered" onClick={() => play('compare', text, url)}>
              {playing === 'as:compare' ? stop : t('Nghe mẫu rồi nghe mình', 'Play model then me')}
            </button>}
          </>}
        </div>}
        <small>{t('Tối đa ', 'Up to ')}{seconds}{t(' giây. Tự nghe, không chấm phát âm. Bản thu chỉ ở máy này và được xóa khi đổi bước hoặc rời bài.',
          ' seconds. Self-review only, no pronunciation score. Audio stays on this device until you change steps or leave.')}</small>
      </div>}
      {error && <div className="asError" role="alert" ref={notice}>
        <p>{errors[error] || ui(error)}</p>
        {!bundled && !solo && ['voice', 'timeout'].includes(error) && <button type="button" className="bordered" onClick={useFallback}>
          {t('Dùng bản thu: ', 'Use recording: ')}{fallback}
        </button>}
      </div>}
      {solo && <label className="asCheck"><input type="checkbox" checked={checked} onChange={e => setChecked(e.target.checked)} />
        {line.stress ? t('Tôi đã nhấn rõ từ được đánh dấu.', 'I stressed the marked word.')
          : t('Tôi đã ngắt nhẹ đúng chỗ.', 'I paused at the marked break.')}</label>}
      {checked && <p role="status">{t('Đổi tình huống ở đầu bài để thử câu khác.', 'Choose a different situation above to try another sentence.')}</p>}
      {canContinue && <div className="asNext">
        <button type="button" className="bordered" disabled={busy} onClick={() => advance(pair && success)}>
          {step + 1 === count ? t('Luyện lại', 'Start over')
            : pair ? t('Thử cặp từ mới', 'Try a new pair')
            : shadow ? t('Tự nói câu mới', 'Try a new sentence')
            : step + 1 === lesson.chunks.length ? t('Thử nhại đuổi', 'Try shadowing') : t('Cụm tiếp theo', 'Next chunk')}
        </button>
      </div>}
    </>
  )
}

function EchoText({ line, t, solo, shadow }) {
  const { text, stress, pause } = line
  const target = stress || pause
  const i = target ? text.lastIndexOf(target) : -1
  return (
    <>
      <p>{solo ? t('Không có mẫu. Đổi tình huống nhưng giữ cách ngắt hoặc nhấn vừa tập.', 'No model this time. Use the rhythm you just practiced in this new situation.')
        : shadow ? t('Đeo tai nghe. Nói sau mẫu một nhịp, không dừng giữa các cụm. Có thể bỏ qua bước này.',
          'Use headphones. Stay one beat behind the model, without stopping between chunks. You can skip this step.')
        : t('Nghe hết cụm, chờ giọng mẫu dừng rồi nhắc lại.', 'Listen to the whole chunk. Wait for the voice to stop, then repeat.')}</p>
      <p className="asLine" lang="en">{i < 0 ? text : <>
        {text.slice(0, i)}{stress ? <mark>{stress}</mark> : <>{pause}<b aria-hidden="true"> /</b></>}{text.slice(i + target.length)}
      </>}</p>
      <p>{stress ? t('Nhấn rõ từ ', 'Stress the word ') : pause ? t('Ngắt nhẹ sau ', 'Pause briefly after ')
        : t('Nói liền cụm này, đừng ngắt giữa các từ.', 'Say this chunk together, without pausing between words.')}
        {target && <strong lang="en">{stress || pause.replace(',', '')}.</strong>}</p>
    </>
  )
}
