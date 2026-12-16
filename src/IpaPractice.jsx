import { PracticePack } from './PracticePack.jsx'
import React, { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { Headphones, Mic, Square, Volume2 } from 'lucide-react'
import { record } from './audio.js'
import { contrasts, localUsVoice } from './ipaPractice.js'
import teacherData from './ipaTeacherData.js'
import { IpaTeacher } from './IpaTeacher.jsx'
import { Select } from './Select.jsx'
import { useUiLanguage, useUiText } from './UiLanguage.jsx'
import './ipaPractice.css'

const sources = { ipa: Object.entries(teacherData).map(([sound, data]) => ({ sound, ...data })) }

export function IpaPractice(props) {
  return <PracticePack sources={sources}>{({ ipa }) =>
    <IpaSession {...props} guides={Object.fromEntries(ipa.map(row => [row.sound, row]))} />
  }</PracticePack>
}

function IpaSession({ guides, listen, off, playing, wordAudio }) {
  const lang = useUiLanguage()
  const t = (vi, en) => lang === 'en' ? en : vi
  const [pair, setPair] = useState(contrasts[0])
  const [index, setIndex] = useState(0)
  const [busy, setBusy] = useState(false)
  const [results, setResults] = useState([])
  const panel = useRef(null)
  const last = index === pair.rounds.length - 1
  const groups = {
    vowel: t('Nguyên âm đơn', 'Vowels'),
    glide: t('Nguyên âm đôi', 'Diphthongs'),
    consonant: t('Phụ âm', 'Consonants'),
  }
  function choose(next, step = 0) {
    off()
    setPair(next)
    setIndex(step)
    if (!step) setResults([])
    panel.current.querySelector('select').focus({ preventScroll: true })
    panel.current.closest('dialog').scrollTop = 0
  }
  return (
    <div className="ipaPractice" ref={panel}>
      <div className="ipaPicker">
        <div className="row">
          <strong>{t('Chọn cặp âm', 'Choose a contrast')}</strong>
          <small lang="en">General American</small>
        </div>
        <Select value={pair.id} disabled={busy} aria-label={t('Chọn cặp âm', 'Choose a contrast')}
          onChange={e => choose(contrasts.find(item => item.id === e.target.value))}>
          {Object.entries(groups).map(([id, label]) => (
            <optgroup key={id} label={label}>
              {contrasts.filter(c => c.group === id).map(c => (
                <option key={c.id} value={c.id}>
                  /{c.phones[0]}/ · /{c.phones[1]}/　{c.rounds[0].words.join(' / ')}
                </option>
              ))}
            </optgroup>
          ))}
        </Select>
      </div>
      <IpaRound key={pair.id + index} {...{ guides, pair, index, t, lang, listen, playing, off, wordAudio, busy, setBusy }}
        onResult={correct => setResults(old => [...old, correct])}
        useBuiltIn={choose} />
      <div className="ipaFooter">
        <div aria-live="polite">
          <strong>{t('Cặp từ', 'Word pair')} {index + 1}/{pair.rounds.length}</strong>
          {!!results.length && <small>{t('Nghe đúng', 'Listening')}: {results.filter(Boolean).length}/{results.length}</small>}
        </div>
        <button className="bordered" type="button" disabled={busy} onClick={() => choose(pair, last ? 0 : index + 1)}>
          {last ? t('Luyện lại', 'Start over') : t('Cặp từ tiếp', 'Next pair')}
        </button>
      </div>
    </div>
  )
}

function IpaRound({ guides, pair, index, t, lang, listen, playing, off, wordAudio, busy, setBusy, onResult, useBuiltIn }) {
  const ui = useUiText()
  const { words, before, after } = pair.rounds[index]
  const [selected, select] = useState(0)
  const [speaking, setSpeaking] = useState(false)
  const [guided, setGuided] = useState(null)
  const [target, setTarget] = useState(null)
  const [heard, setHeard] = useState(false)
  const [answer, setAnswer] = useState(null)
  const [error, setError] = useState('')
  const [mic, setMic] = useState('idle')
  const [take, setTake] = useState(null)
  const recorder = useRef(null)
  const voice = useRef(null)
  const alert = useRef(null)
  const followUp = useRef(null)
  const recordButton = useRef(null)
  const word = words[selected]
  const sound = pair.phones[selected]
  const repeatText = guided?.text ?? word
  const limit = guided?.kind === 'sentence' ? 12 : 6
  const mine = take?.text === repeatText ? take.url : null
  // Match both voices. A change of speaker would give away some answers
  // (e.g. “sit” vs “seat”) without having to distinguish the sounds.
  const builtIn = words.every(wordAudio)
  const answered = answer !== null
  useEffect(() => {
    // Chrome populates the list asynchronously after the first lookup.
    window.speechSynthesis?.getVoices?.()
  }, [])
  useLayoutEffect(() => {
    if (error) alert.current?.scrollIntoView({ block: 'nearest' })
  }, [error])
  useLayoutEffect(() => () => recorder.current?.controller.abort(), [])
  useEffect(() => () => { if (take) URL.revokeObjectURL(take.url) }, [take])
  const interrupt = useEffectEvent(() => {
    if (!document.hidden) return
    off()
    if (recorder.current) {
      cancel()
      setError(ui('Đã dừng micrô khi trang bị ẩn. Hãy thử thu lại.'))
    }
  })
  useEffect(() => {
    const onChange = () => interrupt()
    document.addEventListener('visibilitychange', onChange)
    return () => document.removeEventListener('visibilitychange', onChange)
  }, [])
  useLayoutEffect(() => {
    if (answered) followUp.current?.focus()
  }, [answered])
  useLayoutEffect(() => {
    if (speaking) recordButton.current?.focus()
  }, [speaking, mic])
  useLayoutEffect(() => {
    // A guide target requests practice; merely switching sides should not
    // scroll a learner away from the new articulation guide.
    if (guided) recordButton.current?.focus()
  }, [guided])
  const stalled = useEffectEvent(() => {
    off()
    setError(playing === 'ipa:mine' ? 'replay' : playing.startsWith('ipa:guide:') ? 'guideVoice'
      : playing === 'ipa:guided-compare' ? 'compareVoice' : 'voice')
  })
  useEffect(() => {
    if (!playing.startsWith('ipa:')) return
    // Some speech engines neither start nor emit an error if no voice is installed.
    const wait = playing === 'ipa:guided-compare' ? 30000 : playing === 'ipa:mine' ? 18000 : 12000
    const timer = setTimeout(() => stalled(), wait)
    return () => clearTimeout(timer)
  }, [playing])
  function stop() {
    off()
    setError('')
  }
  function playSample(token, example, options = {}) {
    setError('')
    if (!builtIn && !voice.current) {
      voice.current = localUsVoice(window.speechSynthesis?.getVoices?.() || [])
      if (!voice.current) {
        off()
        setError('voice')
        return
      }
    }
    listen(token, example, builtIn ? wordAudio(example) : null, 1, false, {
      voice: 'device', deviceVoice: voice.current, onFailure: () => setError('voice'), ...options,
    })
  }
  // Guided phrases do not use the pair's audio eligibility: a bundled
  // word does not mean a device has an on-device US voice for a sentence.
  function playLine(token, text, kind, after) {
    setError('')
    const sample = kind === 'word' ? wordAudio(text) : null
    const deviceVoice = sample ? undefined : localUsVoice(window.speechSynthesis?.getVoices?.() || [])
    const onFailure = () => setError(after ? 'compareVoice' : 'guideVoice')
    if (!sample && !deviceVoice) {
      off()
      onFailure()
      return
    }
    listen(token, text, sample, 0.85, false, { voice: 'device', deviceVoice, after, onFailure })
  }
  function changeSide(side) {
    stop()
    setGuided(null)
    select(side)
  }
  function quiz() {
    const choice = target ?? Math.floor(Math.random() * 2)
    setTarget(choice)
    playSample('ipa:quiz', words[choice], { onComplete: () => setHeard(true) })
  }
  function respond(choice) {
    if (!heard || answered) return
    stop()
    setAnswer(choice)
    select(target)
    onResult(choice === target)
  }
  function mode(speak, line = null) {
    stop()
    setGuided(line)
    setSpeaking(speak)
  }
  function resetMic() {
    recorder.current = null
    setMic('idle')
    setBusy(false)
  }
  function cancel() {
    recorder.current?.controller.abort()
    resetMic()
  }
  async function capture() {
    if (recorder.current) return
    stop()
    setBusy(true)
    setMic('waiting')
    const controller = new AbortController()
    const session = { controller }
    recorder.current = session
    try {
      session.finish = await record(controller.signal, () => {}, blob => {
        if (recorder.current !== session) return
        resetMic()
        if (blob) setTake({ text: repeatText, url: URL.createObjectURL(blob) })
        else setError('silence')
      }, limit)
      if (recorder.current === session) setMic('recording')
    } catch (e) {
      if (recorder.current !== session) return
      resetMic()
      setError(ui(e.message))
    }
  }
  const fallback = !builtIn && error === 'voice'
  const guideError = t('Không phát được mẫu này. Bạn vẫn có thể tự đọc và ghi âm. Để nghe câu mẫu, hãy cài giọng Anh Mỹ trên máy.',
    'This sample is unavailable. You can still read and record it. Install a local US English voice to hear sentences.')
  const messages = {
    compareVoice: guideError,
    voice: builtIn
      ? t('Không phát được bản mẫu. Kiểm tra kết nối rồi thử lại.', 'Could not play the sample. Check your connection and try again.')
      : t('Không phát được giọng tiếng Anh. Cài giọng Anh Mỹ trên thiết bị hoặc thử cặp có bản thu.',
        'Could not play an English voice. Install a US English voice or try a recorded pair.'),
    silence: t('Chưa thu được tiếng. Nói gần micrô hơn rồi thử lại.', 'No speech captured. Move closer to the microphone and retry.'),
    replay: t('Không nghe lại được bản thu. Hãy thử ghi lại.', 'Could not play your recording. Try recording again.'),
  }
  return (
    <>
      <div className="ipaExamples" role="group" aria-label={t('Nghe và chọn từ để luyện', 'Listen and choose a word')}>
        {words.map((example, i) => {
          const token = 'ipa:word:' + i
          const PlayIcon = playing === token ? Square : Volume2
          return (
            <button type="button" key={example} disabled={busy} aria-pressed={selected === i}
              aria-label={(playing === token ? t('Dừng', 'Stop') : t('Nghe', 'Hear')) + ' ' + example + ' /' + pair.phones[i] + '/'}
              onClick={() => { changeSide(i); playSample(token, example) }}>
              <strong lang="en"><PlayIcon aria-hidden="true" />{example}</strong>
              <span lang="en-fonipa">/{before}<b>{pair.phones[i]}</b>{after}/</span>
            </button>
          )
        })}
      </div>
      <IpaTeacher model={guides[sound]} {...{ sound, word, lang, t, busy, stop, playing, playLine }}
        other={pair.phones[1 - selected]} changeSound={() => changeSide(1 - selected)}
        repeatLine={line => mode(true, line)} voiceError={error === 'guideVoice' ? guideError : ''} />
      <div className="ipaModes" role="group" aria-label={t('Cách luyện', 'Practice mode')}>
        <button type="button" disabled={busy} aria-pressed={!speaking} onClick={() => mode(false)}>
          <Headphones aria-hidden="true" />{t('Nghe phân biệt', 'Listen')}
        </button>
        <button type="button" disabled={busy} aria-pressed={speaking} onClick={() => mode(true, guided)}>
          <Mic aria-hidden="true" />{t('Nói theo', 'Repeat')}
        </button>
      </div>
      {!speaking ? (
        <div className="ipaExercise">
          <button type="button" className="primary" onClick={quiz}>
            {playing === 'ipa:quiz' ? t('Dừng phát', 'Stop playback') : heard ? t('Nghe lại từ', 'Replay word') : t('Nghe từ bí mật', 'Play hidden word')}
          </button>
          {!answered ? (
            <>
              <small>{t('Bạn nghe thấy từ nào?', 'Which word did you hear?')}</small>
              <div className="ipaAnswers">
                {words.map((option, i) => (
                  <button type="button" lang="en" className="bordered" key={option} disabled={!heard} onClick={() => respond(i)}>
                    {option}
                  </button>
                ))}
              </div>
            </>
          ) : (
            <>
              <p className="ipaFeedback" role="status" data-correct={answer === target}>
                <strong>{answer === target ? t('Đúng rồi!', 'Correct!') : t('Chưa đúng.', 'Not quite.')}</strong>{' '}
                {t('Từ vừa nghe:', 'You heard:')} <b lang="en">{words[target]}</b> /{before}{pair.phones[target]}{after}/.
              </p>
              <button type="button" className="bordered" ref={followUp} onClick={() => { select(target); mode(true) }}>
                <Mic aria-hidden="true" />{t('Nói theo', 'Repeat')}: {words[target]}
              </button>
            </>
          )}
          <small>{builtIn ? t('Bản thu có sẵn', 'Recorded examples') : t('Giọng thiết bị · Anh Mỹ', 'Device voice · US English')}</small>
        </div>
      ) : (
        <div className="ipaExercise">
          <div role="status">
            {mic === 'waiting' ? t('Đang chờ quyền dùng micrô', 'Waiting for microphone access')
              : mic === 'recording' ? t('Đang ghi âm', 'Recording') : t('Nói theo', 'Repeat')}: <strong lang="en">{repeatText}</strong> · {t('âm', 'sound')} /{sound}/
          </div>
          {busy ? (
            <div className="ipaAnswers">
              {mic === 'recording' && <button className="primary" type="button" ref={recordButton} onClick={() => recorder.current.finish()}>
                <Square aria-hidden="true" />{t('Dừng ghi', 'Stop')}
              </button>}
              <button className="bordered" type="button" ref={mic === 'waiting' ? recordButton : undefined} onClick={cancel}>{t('Hủy ghi âm', 'Cancel recording')}</button>
            </div>
          ) : (
            <>
              <button type="button" className="primary" ref={recordButton} onClick={capture}>
                <Mic aria-hidden="true" />{mine ? t('Ghi lại', 'Record again') : t('Ghi âm', 'Record')}
              </button>
              {mine && <>
                <button type="button" className="bordered"
                  onClick={() => { setError(''); listen('ipa:mine', '', mine, 1, false, { voice: 'device', onFailure: () => setError('replay') }) }}>
                  {playing === 'ipa:mine' ? t('Dừng phát', 'Stop playback') : t('Nghe bản thu', 'My recording')}
                </button>
                <button type="button" className="bordered"
                  onClick={() => guided ? playLine('ipa:guided-compare', repeatText, guided.kind, mine)
                    : playSample('ipa:compare', word, { after: mine })}>
                  {playing === 'ipa:compare' || playing === 'ipa:guided-compare' ? t('Dừng so sánh', 'Stop comparison') : ui('Nghe mẫu rồi nghe lại')}
                </button>
              </>}
            </>
          )}
          <small>{t('Tối đa ' + limit + ' giây. Tự so sánh, không chấm phát âm. Bản thu chỉ ở máy này, xóa khi đổi cặp từ hoặc đóng.',
            'Up to ' + limit + ' seconds. Self-comparison only, no pronunciation score. Audio stays on this device until you change pairs or close.')}</small>
        </div>
      )}
      {error && error !== 'guideVoice' && <div ref={alert} className="ipaError" role="alert">
        <p>{messages[error] || error}</p>
        {fallback && contrasts.filter(c => c.rounds[0].words.every(wordAudio)).map(c => (
          <button key={c.id} type="button" className="bordered" disabled={busy} onClick={() => useBuiltIn(c)}>
            {t('Dùng bản thu: ', 'Use recordings: ')}{c.rounds[0].words.join(' / ')}
          </button>
        ))}
      </div>}
    </>
  )
}
