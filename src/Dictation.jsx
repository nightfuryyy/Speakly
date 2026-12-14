import { useUiText } from './UiLanguage.jsx'
import { MissedCards } from './CardButton'
import React, { useState, useMemo, useEffect, useRef } from 'react'
import {
  Mic,
  Play,
  Pause,
  Repeat,
  RotateCcw,
  Shuffle,
  ArrowRight,
  ChevronDown,
  Headphones,
  CheckCheck,
  LoaderCircle,
  Lightbulb,
  History,
  SlidersHorizontal,
} from 'lucide-react'
import { localClips, scoreText, words, shuffle } from './dictation'
import { loadAudio, slice } from './movieAudio'
import { YouTubePlayer } from './YouTube.jsx'
import { clock } from './subtitles'
import { useContent } from './Curriculum'
import './mistakes.css'

const mistakesKey = 'speakly-dictation-mistakes'
const mistakesLimit = 12

function exerciseKey(clip, movie, dialogue) {
  return JSON.stringify([movie?.id ?? null, dialogue, movie ? clip.index : clip.url])
}

export function dictationBank(films, dialogues) {
  const examples = dialogues.map((d) => ({ ...d, title: films[d.film].title }))
  const singles = films.flatMap((f, film) =>
    f.cues.map((c) => ({ ...c, film, title: f.title, lines: [c.text] })),
  )
  const bundledExercises = new Map(
    [
      [true, examples],
      [false, singles],
    ].flatMap(([dialogue, clips]) =>
      clips.map((clip) => [exerciseKey(clip, null, dialogue), { clip, movie: null, dialogue }]),
    ),
  )
  return { examples, singles, bundledExercises }
}

function loadMistakes() {
  try {
    const saved = JSON.parse(localStorage.getItem(mistakesKey))
    if (Array.isArray(saved))
      return saved
        .filter((r) => typeof r?.key === 'string' && Array.isArray(r.wordIndexes))
        .slice(0, mistakesLimit)
        .map(({ key, wordIndexes }) => ({
          key,
          wordIndexes: wordIndexes.filter((i) => Number.isInteger(i) && i >= 0),
        }))
  } catch {}
  return []
}

export function mistakeCount(movie, offset, bank) {
  const mistakes = loadMistakes()
  if (!mistakes.length) return 0
  const exercises = availableExercises(movie, offset, bank.bundledExercises)
  return mistakes.filter(({ key }) => exercises.has(key)).length
}

function missedWordIndexes(edits) {
  const indexes = []
  let reference = 0
  for (const { type } of edits) {
    if (type === 'extra') continue
    if (type === 'wrong' || type === 'missing') indexes.push(reference)
    reference++
  }
  return indexes
}

function AudioExercise({ clip, movie, rate, setRate, paused }) {
  const ui = useUiText()
  const player = useRef()
  const [sound, set] = useState(null)
  const [playing, play] = useState(false)
  const [time, seek] = useState(0)
  const [error, fail] = useState('')
  const [loop, repeat] = useState(false)
  useEffect(() => {
    const controller = new AbortController()
    let url
    async function decode() {
      const audio = await loadAudio(movie, clip, 0, controller.signal)
      if (controller.signal.aborted) return
      const from = clip.origin == null && clip.url ? 0 : clip.start
      const to = clip.end ?? audio.samples.length / audio.rate
      const first = Math.max(0, Math.round((from - audio.origin) * audio.rate))
      const cut = audio.samples.subarray(first, Math.round((to - audio.origin) * audio.rate))
      if (!cut.length) throw Error()
      const bars = Array.from({ length: 88 }, (_, i) => {
        let max = 0
        for (let n = Math.floor((i * cut.length) / 88); n < ((i + 1) * cut.length) / 88; n += 4)
          max = Math.max(max, Math.abs(cut[n]))
        return Math.sqrt(max)
      })
      const scale = Math.max(0.001, ...bars)
      url = URL.createObjectURL(slice(audio, from, to))
      set({ url, length: cut.length / audio.rate, bars: bars.map((n) => 4 + (42 * n) / scale) })
    }
    decode().catch(() => {
      if (!controller.signal.aborted) fail('Không đọc được âm thanh. Thử chọn đoạn khác.')
    })
    return () => {
      controller.abort()
      if (url) URL.revokeObjectURL(url)
    }
  }, [movie, clip])
  useEffect(() => {
    if (paused) player.current?.pause()
  }, [paused])
  useEffect(() => {
    if (player.current) player.current.playbackRate = rate
  }, [rate, sound])
  useEffect(() => {
    if (!playing) return
    let id
    function tick() {
      seek(player.current?.currentTime || 0)
      id = requestAnimationFrame(tick)
    }
    tick()
    return () => cancelAnimationFrame(id)
  }, [playing])
  function toggle(reset = false) {
    const el = player.current
    if (reset) el.currentTime = 0
    if (!reset && !el.paused) el.pause()
    else el.play().catch(() => fail('Trình duyệt không thể phát đoạn này.'))
  }
  if (error)
    return (
      <p className="error" role="alert">
        {error}
      </p>
    )
  if (!sound)
    return (
      <div className="preparing">
        <LoaderCircle className="spin" />
        {ui("Đang chuẩn bị đoạn nghe…")}
      </div>
    )
  return (
    <div className="dictPlayer">
      <audio
        ref={player}
        src={sound.url}
        loop={loop}
        onPlay={() => play(true)}
        onPause={() => play(false)}
        onEnded={() => seek(sound.length)}
      />
      <div className="playerRow">
        <button
          className="playRound"
          aria-label={playing ? ui("Tạm dừng") : ui("Phát đoạn nghe")}
          onClick={() => toggle()}
        >
          {playing ? <Pause fill="currentColor" /> : <Play fill="currentColor" />}
        </button>
        <div className="seekBar">
          {sound.bars.map((height, i) => (
            <i key={i} style={{ height }} className={i / 88 < time / sound.length ? 'heard' : ''} />
          ))}
          <input
            type="range"
            aria-label={ui("Vị trí phát")}
            min="0"
            max={sound.length}
            step=".01"
            value={time}
            onChange={(e) => {
              player.current.currentTime = +e.target.value
              seek(+e.target.value)
            }}
          />
        </div>
      </div>
      <div className="row playExtras">
        <time>
          {clock(time, true).slice(0, -1)} / {clock(sound.length, true).slice(0, -1)}
        </time>
        <div>
          <button onClick={() => toggle(true)} title={ui("Phát từ đầu")} aria-label={ui("Phát từ đầu")}>
            <RotateCcw />
          </button>
          <button onClick={() => repeat(!loop)} aria-pressed={loop} title={ui("Lặp lại")} aria-label={ui("Lặp lại")}>
            <Repeat />
          </button>
          <label className="rate">
            {rate}x<ChevronDown size={14} />
            <select aria-label={ui("Tốc độ nghe")} value={rate} onChange={(e) => setRate(+e.target.value)}>
              {[0.5, 0.75, 1, 1.25].map((v) => (
                <option key={v} value={v}>
                  {v}x
                </option>
              ))}
            </select>
          </label>
        </div>
      </div>
    </div>
  )
}
const labels = { correct: 'Đúng', wrong: 'Sai', missing: 'Thiếu', extra: 'Thừa' }
function Comparison({ result, lines, answer, jump }) {
  const ui = useUiText()
  return (
    <section className="comparison" aria-live="polite">
      <div className="scoreSummary">
        <strong className="scoreRing" style={{ '--score': result.score + '%' }}>
          <span>{result.score}%</span>
        </strong>
        <div>
          <h2>{ui("Độ tương đồng")}</h2>
          <div className="counts">
            {Object.entries(labels).map(([key, label]) => (
              <span className={key} key={key}>
                {ui(label)} {result.totals[key]}
              </span>
            ))}
          </div>
        </div>
      </div>
      <h4>{ui("Đối chiếu từng từ")}</h4>
      <div className="edits" lang="en">
        {result.edits.map(({ type, expected, actual }, i) => (
          <span className={type} key={i} title={ui(labels[type])}>
            {type === 'correct' ? (
              actual
            ) : (
              <>
                {actual && <del>{actual}</del>}
                {type === 'wrong' ? ' → ' : type === 'missing' ? '+ ' : ''}
                {expected && <ins>{expected}</ins>}
              </>
            )}
          </span>
        ))}
      </div>
      <details>
        <summary>{ui("Xem bản chép của bạn")}</summary>
        <p lang="en">{answer}</p>
      </details>
      <MissedCards edits={result.edits} lines={lines} source="Nghe chép" />
      <h4>{ui("Lời thoại gốc")}</h4>
      <div className="script" lang="en">
        {lines.map((line, i) => (
          <p key={i}>
            {line}
            {jump[i] && (
              <button
                lang="vi"
                className="speakLine"
                aria-label={ui('Luyện nói câu {line}', { line: i + 1 })}
                onClick={jump[i]}
              >
                <Mic size={14} />
                {ui("Luyện nói")}
              </button>
            )}
          </p>
        ))}
      </div>
    </section>
  )
}

function ClozeHint({ clip, focusIndexes }) {
  const ui = useUiText()
  const [open, setOpen] = useState(false)
  const focused = new Set(focusIndexes)
  let position = 0
  return (
    <div className="dictCloze">
      <button aria-expanded={open} aria-controls="dictClozeText" onClick={() => setOpen(!open)}>
        <Lightbulb size={16} />
        {ui("Gợi ý điền từ")}
      </button>
      <div id="dictClozeText" className="dictClozeText" hidden={!open} lang="en">
        {open &&
          clip.lines.map((line, i) => {
            const tokens = words(line)
            return (
              <p key={i}>
                {tokens.map((word, j) => {
                  const current = position++
                  const masked =
                    position % 3 === 0 ||
                    word.length >= 7 ||
                    focused.has(current) ||
                    (tokens.length < 3 && j === 0)
                  return (
                    <React.Fragment key={j}>
                      {j > 0 && ' '}
                      {masked ? '____' : word}
                    </React.Fragment>
                  )
                })}
              </p>
            )
          })}
      </div>
    </div>
  )
}

function Round({
  clip,
  movie,
  onSpeak,
  next,
  only,
  rate,
  setRate,
  saveResults,
  paused,
  dialogue,
  review,
  onGrade,
}) {
  const ui = useUiText()
  const { film: films } = useContent()
  const [answer, type] = useState('')
  const [result, grade] = useState(null)
  const input = useRef()
  const count = words(answer).length
  const reviewing = Boolean(review)
  function submit() {
    if (!count || result) return
    const value = scoreText(clip.lines, answer)
    grade(value)
    saveResults((prev) => [{ score: value.score, dialogue }, ...prev].slice(0, 20))
    onGrade(clip, movie, dialogue, value)
  }
  function revise() {
    if (review) type('')
    grade(null)
    requestAnimationFrame(() => input.current?.focus())
  }
  useEffect(() => {
    if (reviewing) input.current?.focus()
  }, [reviewing])
  const focusWords = review && missedWords(clip, review.wordIndexes)
  const jump = clip.lines.map((line, i) => {
    const index = movie
      ? clip.index + i
      : films[clip.film].cues.findIndex((c) => c.text === line && Math.abs(c.start - clip.start) < 24)
    return index < 0 ? null : () => onSpeak(movie ? -1 : clip.film, index)
  })
  const yt = movie?.youtube
  return (
    <section className="training card dictMain" data-guide-key={[clip.film, clip.index, clip.start, dialogue].join(':')}>
      <div className="filmHero">
        <img src="/cinema.svg" alt="" />
        <div className="filmLabel">
          <Headphones size={16} />
          {dialogue ? ui("Đoạn hội thoại") : ui("Một câu")} · {clock(clip.start)}
        </div>
        <div className="filmSelect">
          <span>{clip.title}</span>
        </div>
      </div>
      <div className="dictBody">
        {review && (
          <div className="dictReview">
            <strong>{ui("Đang ôn lỗi")}</strong>
            <button onClick={next}>{ui("Quay lại bài nghe")}</button>
          </div>
        )}
        {yt ? (
          <YouTubePlayer
            id={yt}
            from={clip.start}
            to={clip.end}
            {...{ rate, setRate }}
            disabled={paused}
          />
        ) : (
          <AudioExercise {...{ clip, movie, rate, setRate, paused }} />
        )}
        {movie?.generated && (
          <p className="modeHelp">{ui("Đáp án do Gemini chép lại, có thể khác lời nói thực tế.")}</p>
        )}
        {!result ? (
          <div className="sheet">
            <ClozeHint clip={clip} focusIndexes={review?.wordIndexes} />
            {!!focusWords?.length && (
              <details className="dictWordHint">
                <summary>{ui("Xem từ cần ôn")}</summary>
                <p lang="en">{focusWords.join(' · ')}</p>
              </details>
            )}
            <div className="row">
              <label htmlFor="dictText">{ui("Bản chép của bạn")}</label>
              <small>{ui('{count} từ', { count })}</small>
            </div>
            <textarea
              id="dictText"
              lang="en"
              autoCapitalize="off"
              autoComplete="off"
              autoCorrect="off"
              spellCheck="false"
              value={answer}
              maxLength={2000}
              ref={input}
              placeholder={ui("Nghe và gõ lại những gì bạn nghe được…")}
              onChange={(e) => type(e.target.value)}
              onKeyDown={(e) => {
                if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') {
                  e.preventDefault()
                  submit()
                }
              }}
            />
            <p>{ui("Bỏ qua chữ hoa, dấu câu và xuống dòng.")}</p>
          </div>
        ) : (
          <Comparison jump={jump} result={result} lines={clip.lines} answer={answer} />
        )}
      </div>
      <div className="foot row">
        {result ? (
          <>
            <button onClick={revise}>
              <RotateCcw />
              {ui("Sửa bài")}
            </button>
            {!review && (
              <button className="primary" onClick={next}>
                {only ? ui("Chép lại") : ui("Đoạn tiếp")}
                <ArrowRight />
              </button>
            )}
          </>
        ) : (
          <>
            {!review && (
              <button disabled={only} onClick={next}>
                <Shuffle />
                {ui("Đổi đoạn")}
              </button>
            )}
            <button className="primary" disabled={!count} onClick={submit}>
              <CheckCheck />
              {ui("Chấm điểm")}
            </button>
          </>
        )}
      </div>
    </section>
  )
}
function Deck({ pool, ...props }) {
  const ui = useUiText()
  const [order, setOrder] = useState(() => shuffle(pool.length))
  const [round, setRound] = useState(0)
  function next() {
    setOrder(order.length > 1 ? order.slice(1) : shuffle(pool.length, order[0]))
    setRound((x) => x + 1)
    window.scrollTo(0, 0)
  }
  if (!pool.length)
    return (
      <section className="card noClips">
        <Headphones />
        <h2>{ui("Chưa có đoạn phù hợp")}</h2>
        <p>{ui("Thử chế độ “Một câu” hoặc kiểm tra mốc phụ đề trong tab Theo phim.")}</p>
      </section>
    )
  // A film can gain its first dialogue on a later page. Keep an existing
  // answer when appending clips; never index an empty or shortened shuffle.
  const clip = pool[order[0]] ?? pool[0]
  return <Round key={round + ':' + (clip.url || clip.index)} {...props} next={next} only={pool.length === 1} clip={clip} />
}

function missedWords(clip, wordIndexes) {
  const expected = clip.lines.flatMap(words)
  return [...new Set(wordIndexes.map((index) => expected[index]).filter(Boolean))]
}

function availableExercises(localMovie, offset, bundledExercises) {
  if (!localMovie) return bundledExercises
  const available = new Map(bundledExercises)
  for (const dialogue of [false, true]) {
    for (const clip of localClips(localMovie, offset, dialogue)) {
      available.set(exerciseKey(clip, localMovie, dialogue), {
        clip,
        movie: localMovie,
        dialogue,
      })
    }
  }
  return available
}

function MistakeReview({ mistakes, exercises, selected, onReview, mastered }) {
  const ui = useUiText()
  const ready = mistakes.filter(({ key }) => exercises.has(key))
  const unavailable = mistakes.length - ready.length
  return (
    <section className="card dictMistakes" aria-labelledby="dictMistakesTitle">
      <h2 id="dictMistakesTitle">
        <RotateCcw />
        {ui("Ôn lỗi nghe chép")}
      </h2>
      {mastered && (
        <p className="dictMastered" role="status">
          {ui("Đã ôn xong đoạn này.")}
        </p>
      )}
      {!mistakes.length && <p>{ui("Các đoạn chép chưa đúng sẽ hiện ở đây để bạn nghe và thử lại.")}</p>}
      {!!ready.length && (
        <ul>
          {ready.map(({ key, wordIndexes }) => {
            const { clip, dialogue } = exercises.get(key)
            const label = `${dialogue ? 'Hội thoại' : 'Một câu'} · ${clock(clip.start)}`
            const count = wordIndexes.length
            return (
              <li key={key}>
                <button
                  aria-pressed={key === selected}
                  disabled={key === selected}
                  aria-label={`Ôn lại ${clip.title}, ${label}`}
                  onClick={() => onReview(key)}
                >
                  <span>
                    <strong>{clip.title}</strong>
                    <small>
                      {label}
                      {count ? ` · ${count} từ cần ôn` : ''}
                    </small>
                  </span>
                  <ArrowRight size={16} />
                </button>
              </li>
            )
          })}
        </ul>
      )}
      {!!unavailable && <p>{ui('Mở lại nguồn đã dùng để ôn {count} đoạn hiện chưa có sẵn.', { count: unavailable })}</p>}
    </section>
  )
}

export function Dictation({ localMovie, offset, results, ...props }) {
  const ui = useUiText()
  const { film: films, dictation: { examples, singles, bundledExercises } } = useContent()
  const [source, setSource] = useState(localMovie ? 'local' : 'all')
  const [dialogue, change] = useState(
    () => !localMovie || localClips(localMovie, offset, true).length > 0,
  )
  const [mistakes, setMistakes] = useState(loadMistakes)
  const [selected, selectReview] = useState(null)
  const [mastered, setMastered] = useState(false)
  const movie = source === 'local' ? localMovie : null
  const pool = useMemo(
    () =>
      movie
        ? localClips(movie, offset, dialogue)
        : (dialogue ? examples : singles).filter((d) => source === 'all' || d.film === +source),
    [movie, offset, source, dialogue, singles, examples],
  )
  const exercises = useMemo(() => availableExercises(localMovie, offset, bundledExercises), [localMovie, offset, bundledExercises])
  const review = exercises.get(selected)
  const reviewMistake = mistakes.find(({ key }) => key === selected)

  useEffect(() => {
    try {
      localStorage.setItem(mistakesKey, JSON.stringify(mistakes))
    } catch {}
  }, [mistakes])

  function onGrade(clip, movie, dialogue, result) {
    const key = exerciseKey(clip, movie, dialogue)
    const { wrong, missing, extra } = result.totals
    const correct = wrong + missing + extra === 0
    const queued = mistakes.some((r) => r.key === key)
    setMastered(correct && queued)
    if (correct && !queued) return
    setMistakes((current) => {
      const remaining = current.filter((r) => r.key !== key)
      if (correct) return remaining
      return [{ key, wordIndexes: missedWordIndexes(result.edits) }, ...remaining].slice(
        0,
        mistakesLimit,
      )
    })
  }

  function onReview(key) {
    selectReview(key)
    setMastered(false)
    window.scrollTo(0, 0)
  }

  const average = results.length
    ? Math.round(results.reduce((sum, r) => sum + r.score, 0) / results.length)
    : null
  return (
    <div className="grid dictation">
      {review ? (
        <Round
          key={selected}
          {...props}
          {...review}
          review={reviewMistake ?? { wordIndexes: [] }}
          next={() => selectReview(null)}
          onGrade={onGrade}
        />
      ) : (
        <Deck key={source + '-' + dialogue} {...{ pool, movie, dialogue, onGrade, ...props }} />
      )}
      <aside>
        <MistakeReview {...{ mistakes, exercises, selected, onReview, mastered }} />
        <section className="card dictOptions">
          <h2>
            <SlidersHorizontal />
            {ui("Tùy chọn bài nghe")}
          </h2>
          <label htmlFor="library">{ui("Nguồn âm thanh")}</label>
          <div className="sourceSelect">
            <select
              id="library"
              value={source}
              onChange={(e) => {
                setSource(e.target.value)
                selectReview(null)
              }}
            >
              <option value="all">{ui("Tất cả phim mẫu")}</option>
              {films.map((film, i) => (
                <option key={i} value={i}>
                  {film.title}
                </option>
              ))}
              {localMovie && <option value="local">{localMovie.title}</option>}
            </select>
            <ChevronDown size={17} />
          </div>
          <span>{ui("Kiểu luyện")}</span>
          <div className="modes">
            {['Hội thoại', 'Một câu'].map((label, i) => (
              <button
                key={i}
                aria-pressed={dialogue === !i}
                onClick={() => {
                  change(!i)
                  selectReview(null)
                }}
              >
                {ui(label)}
              </button>
            ))}
          </div>
          <p>
            <Shuffle size={16} />
            {ui('{count} đoạn · Thứ tự ngẫu nhiên', { count: pool.length })}
          </p>
        </section>
        <section className="card dictHistory">
          <h2>
            <History />
            {ui("Kết quả gần đây")}
          </h2>
          {results.length ? (
            <>
              <div className="row">
                <strong>{average}%</strong>
                <span>{ui("Trung bình")} {results.length} {ui("lượt")}</span>
              </div>
              <div className="recent">
                {results.slice(0, 5).map((r, i) => (
                  <span title={r.dialogue ? ui("Hội thoại") : ui("Một câu")} key={i}>
                    {r.score}%
                  </span>
                ))}
              </div>
            </>
          ) : (
            <p>{ui("Chấm bài đầu tiên để theo dõi độ chính xác của bạn.")}</p>
          )}
        </section>
        <section className="tip">
          <h2>
            <Lightbulb />
            {ui("Cách tính điểm")}
          </h2>
          <p>
            {ui("Mỗi từ sai, thiếu hoặc thừa tính một lỗi. Điểm bằng 100% trừ tỷ lệ lỗi trên số từ của bản dài hơn.")}
          </p>
        </section>
      </aside>
    </div>
  )
}
