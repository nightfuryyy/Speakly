import React, { useEffect, useId, useRef, useState } from 'react'
import { Headphones, Music2, Pause, Volume2 } from 'lucide-react'
import { scoreText } from './dictation.js'
import { barSeconds, lyricWord, matchesLyric, renderMelody } from './studioAudio.js'
import './studioAudio.css'

const copy = {
  vi: {
    dictation: 'Nghe và chép', song: 'Luyện cùng bài hát', device: 'Dùng giọng đọc tiếng Anh của trình duyệt. Không gọi API giọng đọc.',
    songNote: 'Nhạc đệm được tạo và phát trên thiết bị. Không có giọng hát. Nút đọc lời dùng giọng đọc của trình duyệt.',
    listen: 'Nghe đoạn này', read: 'Đọc lời mẫu', track: 'Phát nhạc đệm', stop: 'Dừng phát', speed: 'Tốc độ',
    part: (i, n) => `Đoạn ${i}/${n}`, lyric: (i, n) => `Dòng ${i}/${n}`, answer: 'Nhập những gì bạn nghe được',
    blank: 'Từ còn thiếu', check: 'Kiểm tra', show: 'Xem đáp án', hide: 'Ẩn đáp án', retry: 'Làm lại',
    correct: 'Đúng', missing: 'Thiếu', extra: 'Thừa', wrong: 'Chưa đúng', script: 'Nội dung gốc',
    completed: (i, n) => `Đúng ${i}/${n} từ`, lyrics: 'Lời và bản dịch', original: 'Bài hát luyện tiếng Anh do AI tạo', move: 'Chọn đoạn',
    previous: 'Đoạn trước', next: 'Đoạn tiếp', typed: 'Bạn nhập', expected: 'Đáp án', failure: 'Không tạo được nhạc trên thiết bị này. Bạn vẫn có thể luyện lời.',
  },
  en: {
    dictation: 'Listen and type', song: 'Practise with a song', device: 'Uses the browser’s English voice. No voice API is called.',
    songNote: 'Backing track is generated and played on your device. There are no sung vocals. Read the lyrics uses the browser’s speaking voice.',
    listen: 'Play this part', read: 'Read lyrics as a hint', track: 'Play backing track', stop: 'Stop playback', speed: 'Speed',
    part: (i, n) => `Part ${i} of ${n}`, lyric: (i, n) => `Line ${i} of ${n}`, answer: 'Type what you heard',
    blank: 'Missing word', check: 'Check answer', show: 'Show answer', hide: 'Hide answer', retry: 'Try again',
    correct: 'Correct', missing: 'Missing', extra: 'Extra', wrong: 'Needs work', script: 'Transcript',
    completed: (i, n) => `${i} of ${n} words correct`, lyrics: 'Lyrics and translations', original: 'Original AI-created practice song',
    move: 'Choose part', previous: 'Previous part', next: 'Next part', typed: 'You entered', expected: 'Answer', failure: 'The track could not be generated on this device. You can still practise the lyrics.',
  },
}
const scope = 'studioAudio:'

function DevicePlay({ t, label, token, playing, onClick, icon: Icon = Volume2 }) {
  const active = token === playing
  const Symbol = active ? Pause : Icon
  return <button type="button" className="bordered" aria-pressed={active} onClick={onClick}><Symbol aria-hidden="true" size={16} />{active ? t.stop : label}</button>
}
function Speed({ t, speed, setSpeed }) {
  return <label className="studioAudioSpeed">{t.speed}
    <select value={speed} onChange={e => setSpeed(Number(e.target.value))}>
      {[.7, .85, 1, 1.15].map(value => <option key={value} value={value}>{value}×</option>)}
    </select>
  </label>
}
function useDevicePlayer({ listen, off, playing }) {
  const latest = useRef({ off, playing })
  latest.current = { off, playing }
  useEffect(() => () => {
    if (latest.current.playing?.startsWith(scope)) latest.current.off?.()
  }, [])
  return (token, text, url, speed, options = {}) =>
    listen?.(token, text, url, speed, false, { ...options, voice: 'device' })
}
function Dictation({ exercise, t, listen, off, playing }) {
  const id = useId()
  const [part, setPart] = useState(0)
  const [answer, setAnswer] = useState('')
  const [speed, setSpeed] = useState(.85)
  const [score, setScore] = useState(null)
  const [reveal, setReveal] = useState(false)
  const { segments, translations } = exercise, token = scope + 'dictation'
  const play = useDevicePlayer({ listen, off, playing })
  const reset = () => { setAnswer(''); setScore(null); setReveal(false) }
  const move = n => { if (playing === token) off?.(); setPart(n); reset() }
  return <section className="studioAudio" aria-label={t.dictation}>
    <h3><Headphones size={19} aria-hidden="true" /> {t.dictation}</h3>
    <p className="studioAudioNote">{t.device}</p>
    <div className="studioAudioActions">
      <DevicePlay {...{ t, token, playing }} label={t.listen} onClick={() => play(token, segments[part], null, speed)} />
      <Speed {...{ t, speed, setSpeed }} />
    </div>
    <div className="studioAudioParts" role="group" aria-label={t.move}>
      <button type="button" className="bordered" disabled={part === 0} onClick={() => move(part - 1)}>{t.previous}</button>
      <span role="status">{t.part(part + 1, segments.length)}</span>
      <button type="button" className="bordered" disabled={part + 1 >= segments.length} onClick={() => move(part + 1)}>{t.next}</button>
    </div>
    <form onSubmit={e => {
      e.preventDefault()
      if (answer.trim()) { setScore(scoreText([segments[part]], answer)); setReveal(true) }
    }}>
      <label htmlFor={id}>{t.answer}</label>
      <textarea id={id} lang="en" rows={3} maxLength={640} value={answer} onChange={e => { setAnswer(e.target.value); setScore(null) }} />
      <div className="studioAudioActions">
        <button type="submit" className="primary" disabled={!answer.trim()}>{t.check}</button>
        <button type="button" className="bordered" aria-expanded={reveal} onClick={() => setReveal(!reveal)}>{reveal ? t.hide : t.show}</button>
        {(score || answer || reveal) && <button type="button" className="bordered" onClick={reset}>{t.retry}</button>}
      </div>
    </form>
    {score && <p role="status"><strong>{score.score}%</strong> · {t.completed(score.totals.correct, score.totals.correct + score.totals.wrong + score.totals.missing)}</p>}
    {reveal && <div className="studioAudioResult">
      <h4>{t.script}</h4>
      <p lang="en">{segments[part]}</p><p lang="vi">{translations[part]}</p>
      {score && score.edits.some(item => item.type !== 'correct') && <ul>
        {score.edits.filter(item => item.type !== 'correct').map(({ type, expected, actual }, i) => <li key={i}>
          <strong>{t[type]}</strong>{expected && <> · {t.expected}: <span lang="en">{expected}</span></>}
          {actual && <> · {t.typed}: <span lang="en">{actual}</span></>}
        </li>)}
      </ul>}
    </div>}
  </section>
}
function Song({ exercise, t, listen, off, playing }) {
  const { lyrics, translations, notes, blanks } = exercise
  const { current: urls } = useRef(new Set())
  const url = useRef()
  const [currentLine, setCurrentLine] = useState(0)
  const [answers, setAnswers] = useState({})
  const [checked, setChecked] = useState(false)
  const [reveal, setReveal] = useState(false)
  const [error, setError] = useState(false)
  const [speed, setSpeed] = useState(1)
  const show = reveal || checked
  const uid = useId(), track = scope + 'track', speech = scope + 'lyrics'
  const play = useDevicePlayer({ listen, off, playing })
  useEffect(() => () => {
    for (const objectUrl of urls) URL.revokeObjectURL(objectUrl)
    urls.clear()
    url.current = undefined
  }, [urls])
  useEffect(() => { if (playing !== track) setCurrentLine(0) }, [playing, track])
  const targets = lyrics.map((line, i) => lyricWord(line, blanks[i]))
  const scores = targets.map((target, i) => matchesLyric(target.word, answers[i] || ''))
  function playTrack() {
    try {
      setError(false)
      if (!url.current) {
        url.current = URL.createObjectURL(new Blob([renderMelody(notes)], { type: 'audio/wav' }))
        urls.add(url.current)
      }
      play(track, '', url.current, speed, { onTime: seconds => setCurrentLine(Math.min(lyrics.length - 1, Math.floor(seconds / barSeconds))) })
    } catch { setError(true) }
  }
  return <section className="studioAudio" aria-label={t.song}>
    <h3><Music2 size={19} aria-hidden="true" /> {t.song}</h3>
    <p className="studioAudioNote">{t.original} · {t.songNote}</p>
    <div className="studioAudioActions">
      <DevicePlay {...{ t, playing }} token={track} icon={Music2} label={t.track} onClick={playTrack} />
      <DevicePlay {...{ t, playing }} token={speech} label={t.read} onClick={() => play(speech, lyrics.join('\n'), null, speed)} />
      <Speed {...{ t, speed, setSpeed }} />
    </div>
    {error && <p role="alert">{t.failure}</p>}
    <form onSubmit={e => { e.preventDefault(); setChecked(true) }}>
      <ol className="studioAudioLyrics">
        {targets.map(({ before, word, after }, i) => <li key={i} data-current={playing === track && currentLine === i || undefined}>
          <div className="studioAudioLyric" lang="en">
            {before}<label className="studioAudioBlank">
              <span className="studioAudioSrOnly" lang={t === copy.vi ? 'vi' : 'en'}>{t.lyric(i + 1, targets.length)} · {t.blank}</span>
              <input id={uid + '-' + i} type="text" maxLength={60} autoComplete="off" value={answers[i] || ''} onChange={e => {
                setAnswers({ ...answers, [i]: e.target.value }); setChecked(false)
              }} />
            </label>{after}
          </div>
          {show && <p className="studioAudioTranslation">
            {checked && <strong data-correct={scores[i] || undefined}>{scores[i] ? t.correct : t.wrong} · </strong>}
            {t.expected}: <b lang="en">{word}</b><br />
            <span lang="vi">{translations[i]}</span>
          </p>}
        </li>)}
      </ol>
      <div className="studioAudioActions">
        <button type="submit" className="primary" disabled={!Object.values(answers).some(a => a.trim())}>{t.check}</button>
        <button type="button" className="bordered" aria-expanded={show} onClick={() => {
          setReveal(!show); if (checked) setChecked(false)
        }}>{show ? t.hide : t.show}</button>
        {(checked || reveal || Object.keys(answers).length > 0) && <button type="button" className="bordered" onClick={() => {
          setChecked(false); setReveal(false); setAnswers({})
        }}>{t.retry}</button>}
      </div>
    </form>
    {checked && <p role="status">{t.completed(scores.filter(Boolean).length, targets.length)}</p>}
  </section>
}

export function AudioStudio({ kind, exercise, lang, listen, off, playing }) {
  const t = copy[lang] || copy.vi
  if (kind === 'dictation') return <Dictation {...{ exercise, t, listen, off, playing }} />
  if (kind === 'song') return <Song {...{ exercise, t, listen, off, playing }} />
  return null
}
