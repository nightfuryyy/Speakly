import { PracticePack } from './PracticePack.jsx'
import React, { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { ChevronRight, ExternalLink, RotateCcw, Square, Volume2 } from 'lucide-react'
import { useUiLanguage } from './UiLanguage.jsx'
import { localUsVoice } from './ipaPractice.js'
import { dictionaryUrl } from './wordTraps.js'
import { drillOptions, referenceUrl } from './soundDrillLogic.js'
import bundled from './soundDrills.json'
import './wordTraps.css'
import './soundDrills.css'

const modes = {
  stress: ['Trọng âm', 'Stress'],
  endings: ['Âm cuối', 'Endings'],
  linking: ['Nối âm', 'Linking'],
}

export function SoundDrills(props) {
  return <PracticePack sources={bundled}>{data => <DrillSession {...props} drills={data} />}</PracticePack>
}

function DrillSession({ drills, listen, playing, off, wordAudio }) {
  const lang = useUiLanguage()
  const t = (vi, en) => lang === 'en' ? en : vi
  const [mode, setMode] = useState('stress')
  const [progress, setProgress] = useState({})
  const [error, setError] = useState(false)
  const heading = useRef(null)
  const feedback = useRef(null)
  const nextFocus = useRef(null)
  const rounds = drills[mode]
  const { index = 0, answers = [] } = progress[mode] || {}
  const row = rounds[index]
  const info = row[lang]
  const chosen = answers[index]
  const answered = chosen !== undefined
  const last = index === rounds.length - 1
  const right = answers.filter((value, i) => value === rounds[i].answer).length
  const choices = drillOptions(row)
  const target = choices.find(c => c.index === row.answer).label
  const source = referenceUrl(row.source)
  const isDictionary = !!dictionaryUrl(source)
  const focus = mode === 'stress' ? t('Âm tiết nào được nhấn chính?', 'Which syllable has the main stress?') : info.focus

  function stop() {
    off()
    setError(false)
  }
  function play(type, text, speed = 1) {
    const token = 'drill:' + type
    if (playing === token) return stop()
    const clip = text === row.word ? wordAudio(text) : null
    const voice = clip ? undefined : localUsVoice(window.speechSynthesis?.getVoices?.() || [])
    stop()
    if (!clip && !voice) return setError(true)
    listen(token, text, clip, speed, false, { voice: 'device', deviceVoice: voice, onFailure: () => setError(true) })
  }
  const onHide = useEffectEvent(() => { if (document.hidden) stop() })
  const timeout = useEffectEvent(() => { off(); setError(true) })
  useEffect(() => {
    window.speechSynthesis?.getVoices?.()
    document.addEventListener('visibilitychange', onHide)
    return () => document.removeEventListener('visibilitychange', onHide)
  }, [])
  useEffect(() => {
    if (!playing.startsWith('drill:')) return
    const timer = setTimeout(() => timeout(), 18000)
    return () => clearTimeout(timer)
  }, [playing])

  function answer(value) {
    if (answered) return
    stop()
    nextFocus.current = feedback
    setProgress({ ...progress, [mode]: { index, answers: [...answers, value] } })
  }
  function advance() {
    stop()
    nextFocus.current = heading
    setProgress({ ...progress, [mode]: last ? {} : { index: index + 1, answers } })
  }
  useLayoutEffect(() => {
    const el = nextFocus.current?.current
    nextFocus.current = null
    if (!el) return
    el.focus({ preventScroll: true })
    el.scrollIntoView({ block: 'nearest' })
  }, [mode, index, answered])

  function playback(type, text, caption, speed) {
    const active = playing === 'drill:' + type
    return (
      <button type="button" onClick={() => play(type, text, speed)}>
        {active ? <Square size={16}/> : <Volume2 size={16}/>}
        {active ? t('Dừng', 'Stop') : caption}
      </button>
    )
  }

  return (
    <div className="wordTraps soundDrills">
      <div className="wtTabs" role="group" aria-label={t('Chọn kỹ năng', 'Choose a skill')}>
        {Object.entries(modes).map(([key, label]) =>
          <button key={key} type="button" aria-pressed={key === mode} onClick={() => { stop(); setMode(key) }}>
            {t(...label)}
          </button>)}
      </div>
      <div className="sdProgress">
        <small>{t('Câu', 'Question')} {index + 1}/{rounds.length}</small>
        {!!answers.length && <small>{t('Chọn đúng', 'Correct choices')}: {right}/{answers.length}</small>}
      </div>
      <article className="wtCard">
        <div className="wtHeading">
          <div>
            <small>{t(...modes[mode])} · {t('Anh Mỹ', 'US English')}</small>
            <h3 ref={heading} lang="en" tabIndex={-1}>{row.word || row.phrase}</h3>
            {info.meaning && <p>{info.meaning}</p>}
          </div>
        </div>
        <div className="wtActions">
          {row.word && playback('word', row.word, t('Nghe từ', 'Play word'))}
          {playback('phrase', row.phrase, t('Nghe cả cụm', 'Play phrase'))}
          {!row.word && playback('slow', row.phrase, t('Nghe chậm', 'Play slowly'), .82)}
        </div>
        {error && <p role="alert">{t(
          'Chưa phát được mẫu. Hãy cài giọng Anh Mỹ trên thiết bị hoặc tiếp tục bằng chữ.',
          'This sample is unavailable. Install a US English voice on this device or continue with text.')}</p>}
        {source && (isDictionary || answered) && <a className="sdSource" href={source}
          target="_blank" rel="noopener noreferrer" referrerPolicy="no-referrer" onClick={stop}>
          {isDictionary ? t('Nghe từ trên Cambridge (US)', 'Hear the word on Cambridge (US)') :
            t('Xem nguồn tham khảo', 'View reference')}
          <ExternalLink size={15} aria-hidden="true"/>
        </a>}
        <p id="drill-question"><strong>{focus}</strong></p>
        <div className="sdOptions" data-skill={mode} role="group" aria-labelledby="drill-question">
          {choices.map(({ index: value, label }) =>
            <button type="button" key={value} disabled={answered} onClick={() => answer(value)}
              data-match={answered && value === row.answer} data-chosen={chosen === value}>
              <span lang={row.tokens ? 'en' : 'en-fonipa'}>{label}</span>
              {answered && value === row.answer && <b aria-hidden="true">✓</b>}
            </button>)}
        </div>
        {answered && <>
          <section className="sdFeedback" role="status" ref={feedback} tabIndex={-1}>
            <strong>
              {chosen === row.answer ? t('Đúng rồi!', 'Correct!') : t('Chưa đúng mục tiêu.', 'Not the target here.')}
              {' '}{mode === 'stress' ? info.focus : target}
            </strong>
            {row.ipa && <p lang="en-fonipa">/{row.ipa}/</p>}
            <p>{info.explanation}</p>
          </section>
          <div className="sdRepeat">
            <strong>{t('Nói theo', 'Say it aloud')}</strong>
            <p>{info.drill || t('Đọc riêng từ, rồi nói liền cả cụm.', 'Say the word alone, then with the whole phrase.')}</p>
            <p lang="en">{row.phrase}</p>
            {row.word && <div className="wtActions">{playback('slow', row.phrase, t('Nghe chậm', 'Play slowly'), .82)}</div>}
          </div>
          {last && <p>{t('Hoàn thành', 'Finished')} {t(...modes[mode])}: {right}/{rounds.length} {t('lựa chọn đúng.', 'correct choices.')}</p>}
          <button type="button" className="sdNext" onClick={advance}>
            {last ? <><RotateCcw size={17}/>{t('Luyện lại', 'Start over')}</> :
              <>{t('Câu tiếp', 'Next question')}<ChevronRight size={17}/></>}
          </button>
        </>}
      </article>
      <small>{t('Chỉ tính đáp án bạn chọn, không ghi âm hay chấm giọng nói.',
        'Only your choices are checked. Your voice is not recorded or scored.')}</small>
    </div>
  )
}
