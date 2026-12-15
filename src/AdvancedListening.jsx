import React, { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react'
import { EyeOff, Headphones, Square } from 'lucide-react'
import { useUiLanguage } from './UiLanguage.jsx'
import { Select, SpeedSelect } from './Select.jsx'
import { words } from './dictation.js'
import films from './filmCatalog.js'
import { compareMicro, gapsFor, gistClips, microClips } from './advanced-listening-data.js'
import './advanced-listening.css'

export function AdvancedListening({ kind, listen, off, playing }) {
  const lang = useUiLanguage()
  const t = (vi, en) => lang === 'en' ? en : vi
  const clips = kind === 'micro-dictation' ? microClips : gistClips
  return <ListeningDeck key={kind} {...{ clips, lang, t, listen, off, playing }} />
}

function ListeningDeck({ clips, t, ...props }) {
  const [index, setIndex] = useState(0)
  const [attempt, setAttempt] = useState(0)
  const clip = clips[index]

  function open(next) {
    props.off()
    setIndex(next)
    setAttempt(n => n + 1)
  }

  return (
    <div className="advancedListening">
      <div className="alMeta" aria-live="polite">
        <strong>{t('Đoạn', 'Clip')} {index + 1}/{clips.length}</strong>
        {clip.level && <span>{clip.level}</span>}
        <span>{Math.round(clip.duration)} {t('giây', 'seconds')}</span>
      </div>
      <ListeningRound key={attempt} {...{ ...props, clip, t }} focusPlay={attempt > 0}
        retry={() => open(index)} next={() => open((index + 1) % clips.length)}
        last={index === clips.length - 1} />
    </div>
  )
}

function ListeningRound({ clip, lang, t, playing, listen, off, focusPlay, retry, next, last }) {
  const [heard, setHeard] = useState(false)
  const [progress, setProgress] = useState(0)
  const [failed, setFailed] = useState(false)
  const [rate, setRate] = useState(1)
  const [typed, setTyped] = useState('')
  const [result, setResult] = useState(null)
  const [answers, setAnswers] = useState([])
  const [reveal, setReveal] = useState(false)
  const [assisted, setAssisted] = useState(false)
  const [blind, setBlind] = useState(false)
  const player = useRef(null)
  const feedback = useRef(null)
  const token = 'advanced:listen:' + clip.url
  const active = playing === token
  const gist = !!clip.questions
  const question = clip.questions?.[answers.length]
  const done = gist ? !question : !!result

  const stopAudio = useEffectEvent(() => { if (active) off() })
  useLayoutEffect(() => () => stopAudio(), [])
  useLayoutEffect(() => {
    if (done && !blind) feedback.current?.focus()
    else if (focusPlay || blind || answers.length) player.current?.focus()
  }, [focusPlay, answers.length, done, blind])

  const stalled = useEffectEvent(() => {
    off()
    setFailed(true)
  })
  useEffect(() => {
    if (!active) return
    const timeout = setTimeout(() => stalled(), 15000 + (clip.duration / rate) * 1000)
    return () => clearTimeout(timeout)
  }, [active, clip, rate])

  function play() {
    if (active) return off()
    setFailed(false)
    setProgress(0)
    // The built-in recording is the only source. Neither the answer nor the
    // transcript goes to TTS, speech recognition, an AI provider or storage.
    listen(token, '', clip.url, rate, false, {
      voice: 'device',
      onTime: setProgress,
      onComplete() {
        setProgress(clip.duration)
        setHeard(true)
      },
      onFailure() { setFailed(true) },
    })
  }

  function answer(choice) {
    setFailed(false)
    setAnswers([...answers, choice])
    setHeard(false)
    setReveal(false)
    setProgress(0)
  }

  function check() {
    setResult(compareMicro(clip, typed))
  }

  const instruction = gist
    ? answers.length
      ? t('Nghe lại để tìm chi tiết quyết định.', 'Listen again for the key detail.')
      : t('Nghe trọn đoạn rồi chọn ý chính. Chưa cần nhớ từng từ.', 'Listen for the main idea, not every word.')
    : heard
      ? t('Nghe lại nếu cần. Viết hoa và dấu câu không tính là lỗi.', 'Replay as needed. Case and punctuation do not count.')
      : t('Nghe một lượt không nhìn chữ. Sau đó nghe lại và chép lời.', 'Listen once without text. Then replay and type what you hear.')

  return (
    <>
      {!done && <p>{instruction}</p>}
      {blind && <p>{t('Không nhìn chữ, bạn đã nghe rõ hơn chưa?', 'Can you hear it more clearly without the text?')}</p>}
      <div className="alPlayer">
        <button className="primary" type="button" onClick={play} ref={player}>
          {active ? <Square size={16} aria-hidden="true" /> : <Headphones size={18} aria-hidden="true" />}
          {active ? t('Dừng', 'Stop') : failed ? t('Phát lại', 'Retry audio') :
            heard || done || answers.length ? t('Nghe lại', 'Replay') : t('Nghe đoạn này', 'Play clip')}
        </button>
        <SpeedSelect label={t('Tốc độ nghe', 'Playback speed')} {...{ rate, setRate, off }} disabled={active} />
        <progress value={progress} max={clip.duration} aria-label={t('Tiến trình phát', 'Playback progress')} />
      </div>
      {failed && <p role="alert">{t('Không phát được đoạn này. Thử phát lại hoặc chọn đoạn khác.', 'Audio unavailable. Retry or choose another clip.')}</p>}
      {!gist && !done && heard && (
        <div className="alStep">
          <label>
            <strong>{t('Bạn nghe được gì?', 'What did you hear?')}</strong>
            <textarea rows={3} value={typed} maxLength={400} autoCapitalize="off" autoCorrect="off"
              spellCheck={false} autoComplete="off" lang="en" onChange={e => setTyped(e.target.value)} />
          </label>
          <button className="primary" type="button" disabled={active} onClick={check}>
            {words(typed).length ? t('Đối chiếu', 'Check my answer') : t('Chưa nghe ra, xem lời', 'I missed it. Show transcript')}
          </button>
        </div>
      )}
      {question && (
        <div className="alStep" role="group" aria-label={question.prompt[lang]} aria-live="polite">
          <strong>{answers.length + 1}/2 · {question.prompt[lang]}</strong>
          {heard && question.choices.map((choice, i) => (
            <button key={i} type="button" className="bordered alChoice" disabled={active} onClick={() => answer(i)}>
              {choice[lang]}
            </button>
          ))}
        </div>
      )}
      {done && (
        <div hidden={blind} className="alFeedback" tabIndex={-1} ref={feedback}>
          {gist
            ? <GistResult {...{ clip, answers, assisted, lang, t }} />
            : <DictationResult {...{ clip, result, lang, t }} />}
        </div>
      )}
      {gist && !blind && (heard || done) && (
        <div className="alStep">
          <button type="button" className="bordered" aria-expanded={reveal} onClick={() => {
            if (!done && !reveal) setAssisted(true)
            setReveal(!reveal)
          }}>{reveal ? t('Ẩn lời', 'Hide transcript') : t('Xem lời bài nghe', 'Show transcript')}</button>
          {reveal && <p lang="en" className="alTranscript">{clip.text}</p>}
        </div>
      )}
      <div className="alActions">
        {done && (
          <>
            <button className="bordered" type="button" disabled={active} onClick={() => {
              setBlind(!blind)
              if (!blind) play()
            }}>
              {!blind && <EyeOff size={17} aria-hidden="true" />}
              {blind ? t('Xem lại kết quả', 'Show results') : t('Nghe lại không nhìn chữ', 'Replay without text')}
            </button>
            {!gist && <button type="button" className="bordered" onClick={retry}>{t('Chép lại', 'Try again')}</button>}
          </>
        )}
        <button type="button" className={done ? 'primary' : 'bordered'} onClick={next}>
          {last ? t('Luyện lại từ đầu', 'Start over') : done ? t('Thử đoạn mới', 'Try a new clip') : t('Đổi đoạn', 'Skip clip')}
        </button>
      </div>
    </>
  )
}

// Preserve the exact punctuation in the reference; only missed or replaced
// words are marked. Extra words have no target span and appear below.
function MarkedTranscript({ text, edits }) {
  let offset = 0
  const parts = []
  for (const { expected, type } of edits) {
    if (!expected) continue
    const start = text.indexOf(expected, offset)
    if (start < 0) return text
    parts.push(text.slice(offset, start))
    parts.push(type === 'correct' ? expected : <mark key={start}>{expected}</mark>)
    offset = start + expected.length
  }
  return <>{parts}{text.slice(offset)}</>
}

function DictationResult({ clip, result, lang, t }) {
  const [reasons, setReasons] = useState({})
  const { correct, missing, wrong, extra } = result.totals
  const gaps = gapsFor(result.edits)
  const film = films[clip.film]
  const causes = {
    sound: [t('Không nghe ra', 'Missed the sounds'), t('Nghe chậm cụm này, rồi thử lại ở tốc độ thường.', 'Listen for this chunk slowly, then at normal speed.')],
    meaning: [t('Chưa biết từ', 'Unknown vocabulary'), t('Kiểm tra nghĩa trong câu rồi tự đặt một câu mới.', 'Check the meaning in context, then make your own sentence.')],
    spelling: [t('Sai chính tả', 'Spelling'), t('Nhìn cách viết, ẩn lời rồi gõ lại từ trí nhớ.', 'Check the spelling, hide the text, then type from memory.')],
  }
  return (
    <>
      <strong>{t('Từ đúng', 'Words matched')}: {correct}/{correct + missing + wrong}
        {extra > 0 && ' · ' + t('Thừa', 'Extra') + ': ' + extra}</strong>
      <p lang="en" className="alTranscript"><MarkedTranscript text={clip.text} edits={result.edits} /></p>
      <p><strong lang="en">{clip.phrase}</strong> · {clip.meaning[lang]}</p>
      {gaps.length > 0 && <p>{t('Bạn vướng ở đâu? Chọn lý do cho từng chỗ khác biệt.', 'What tripped you up? Pick a reason for each difference.')}</p>}
      {gaps.map(({ actual, expected }, i) => (
        <div className="alGap" key={i}>
          {actual && <p>{t('Bạn gõ', 'You typed')}: <del lang="en">{actual}</del></p>}
          {expected && <p>{actual ? t('Lời đúng', 'Target') : t('Thiếu', 'Missing')}: <strong lang="en">{expected}</strong></p>}
          {!expected && <strong>{t('Thừa từ', 'Extra words')}</strong>}
          <Select aria-label={t('Lý do', 'Reason') + ' ' + (i + 1) + ': ' + (expected || actual)}
            value={reasons[i] || ''} onChange={e => setReasons({ ...reasons, [i]: e.target.value })}>
            <option value="">{t('Chọn lý do', 'Pick a reason')}</option>
            {Object.entries(causes).map(([id, [name]]) => <option key={id} value={id}>{name}</option>)}
          </Select>
          {reasons[i] && <small role="status">{causes[reasons[i]][1]}</small>}
        </div>
      ))}
      {film && <small>{t('Trích đoạn', 'Excerpt')}: <a target="_blank" rel="noreferrer" href={film.source}>{film.title}</a>
        {' · '}{film.credit} · <a target="_blank" rel="noreferrer" href={film.licenseUrl}>{film.license}</a></small>}
    </>
  )
}

function GistResult({ clip, answers, assisted, lang, t }) {
  return (
    <>
      {assisted && <small>{t('Bạn đã mở xem lời bài nghe. Thử đoạn mới mà không nhìn chữ nhé.', 'You used the transcript. Try the next clip without it.')}</small>}
      {clip.questions.map(({ choices, answer, evidence }, i) => {
        const correct = answer === answers[i]
        return (
          <div className="alGap" key={i}>
            <strong>{i ? t('Chi tiết', 'Detail') : t('Ý chính', 'Main idea')} · {correct ? t('Đúng', 'Correct') : t('Chưa đúng', 'Not quite')}</strong>
            {!correct && <p>{t('Bạn chọn', 'You chose')}: <del>{choices[answers[i]][lang]}</del></p>}
            <p>{choices[answer][lang]}</p>
            <small>{t('Dấu hiệu', 'Listen for')}: <span lang="en">“{evidence}”</span></small>
          </div>
        )
      })}
    </>
  )
}
