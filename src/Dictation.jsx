import { useUiText } from './UiLanguage.jsx'
import { Select, SpeedSelect } from './Select.jsx'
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
  Headphones,
  CheckCheck,
  Check,
  ListVideo,
  LoaderCircle,
  Lightbulb,
  History,
  SlidersHorizontal,
} from 'lucide-react'
import { localClips, scoreText, words, shuffle } from './dictation'
import { loadAudio, slice } from './movieAudio'
import { wav } from './audio'
import { YouTubePlayer } from './YouTube.jsx'
import { clock } from './subtitles'
import { captionRows, filmRows, sceneInput, sceneClips, hasSceneWindow, chooseScenes, sceneMin, transcriptBatches } from './segmentDialogue.js'
import filmAlignment from './film-caption-times.json'
import { useContent } from './Curriculum'
import './mistakes.css'

const mistakesKey = 'speakly-dictation-mistakes'
const mistakesLimit = 12

function exerciseKey(clip, movie, dialogue) {
  return JSON.stringify([movie?.id ?? null, dialogue, clip.semanticId ?? (movie ? clip.index : clip.url)])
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
  const exercises = availableExercises(movie, offset, bank, loadGroups())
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
      const from = clip.origin == null && clip.url ? 0 : (clip.playFrom ?? clip.start)
      const to = clip.playTo ?? clip.end ?? audio.samples.length / audio.rate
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
          <SpeedSelect label={ui("Tốc độ nghe")} {...{ rate, setRate }} />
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
          <h2>{ui("Độ chính xác")}</h2>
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
  sceneNav,
  markActivity,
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
      ? (clip.sourceIndexes?.[i] ?? clip.index + i)
      : films[clip.film].cues.findIndex((c) => c.text === line && Math.abs(c.start - clip.start) < 24)
    return index < 0 ? null : () => onSpeak(movie ? -1 : clip.film, index)
  })
  const [trimFrom,setTrimFrom] = useState(0)
  const [trimTo,setTrimTo] = useState(0)
  const playFrom = Math.max(0,(clip.playFrom ?? clip.start) + trimFrom)
  const playTo = Math.max(playFrom+.4,(clip.playTo ?? clip.end) + trimTo)
  const yt = movie?.youtube
  return (
    <section className="training card dictMain" onInputCapture={markActivity} onClickCapture={markActivity}
      data-guide-key={[clip.film, clip.index, clip.start, dialogue].join(':')}>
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
      <div className="dictBody" ref={sceneNav?.exercise} tabIndex={sceneNav ? -1 : undefined}>
        {sceneNav && (
          <button type="button" className="dictSceneJump" aria-controls="dictScenes" onClick={sceneNav.showList}>
            <ListVideo />
            {sceneNav.current < 0 ? ui('Cảnh AI đã chọn') :
              ui('Chọn cảnh · {current}/{total}', { current: sceneNav.current + 1, total: sceneNav.total })}
          </button>
        )}
        {review && (
          <div className="dictReview">
            <strong>{ui("Đang ôn lỗi")}</strong>
            <button onClick={next}>{ui("Quay lại bài nghe")}</button>
          </div>
        )}
        {yt ? (
          <YouTubePlayer
            id={yt}
            from={playFrom}
            to={playTo}
            {...{ rate, setRate }}
            disabled={paused}
          />
        ) : (
          <AudioExercise {...{ clip, movie, rate, setRate, paused }} />
        )}
        {yt && clip.semanticId && <details className="dictTrim">
          <summary>{ui('Tinh chỉnh điểm cắt')}</summary>
          <p>{ui('Kéo nhẹ điểm đầu hoặc cuối nếu phụ đề lệch lời thoại.')}</p>
          <div>
            <label>{ui('Điểm đầu')} <output>{clock(playFrom,true)}</output>
              <input type="range" min={-1} max={1} step={.1} value={trimFrom} onChange={e=>setTrimFrom(+e.target.value)} />
            </label>
            <label>{ui('Điểm cuối')} <output>{clock(playTo,true)}</output>
              <input type="range" min={-1} max={1} step={.1} value={trimTo} onChange={e=>setTrimTo(+e.target.value)} />
            </label>
            <button type="button" className="bordered" onClick={()=>{setTrimFrom(0);setTrimTo(0)}}>{ui('Về mốc tự động')}</button>
          </div>
        </details>}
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
function Deck({ pool, scene, nextScene, ...props }) {
  const ui = useUiText()
  const [order, setOrder] = useState(() => scene ? [] : shuffle(pool.length))
  const [round, setRound] = useState(0)
  function next() {
    if (scene) nextScene()
    else setOrder(order.length > 1 ? order.slice(1) : shuffle(pool.length, order[0]))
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
  const clip = scene ?? pool[order[0]] ?? pool[0]
  return <Round key={round + ':' + (clip.semanticId || clip.url || clip.index)} {...props} next={next} only={pool.length === 1} clip={clip} />
}

function SceneList({ clips, current, onPick, target }) {
  const ui = useUiText()
  const list = useRef(null)
  useEffect(() => {
    // Follow Next inside the list without moving the page away from the player.
    const row = list.current.children[current]
    if (!row) return
    const top = row.offsetTop, bottom = top + row.offsetHeight
    const box = list.current
    if (top < box.scrollTop) box.scrollTop = top
    else if (bottom > box.scrollTop + box.clientHeight) box.scrollTop = bottom - box.clientHeight
  }, [current])
  return (
    <section className="card dictScenes" aria-labelledby="dictSceneTitle">
      <div className="row">
        <h2 id="dictSceneTitle"><ListVideo />{ui('Cảnh AI đã chọn')}</h2>
        <span role="status">{current >= 0 && `${current + 1} / `}{clips.length}</span>
      </div>
      <ol id="dictScenes" ref={list}>
        {clips.map((clip, i) => (
          <li key={clip.semanticId}>
            <button type="button" ref={i === Math.max(0, current) ? target : null}
              aria-current={i === current || undefined} onClick={() => onPick(clip, i)}>
              <span>
                <strong>{ui('Cảnh {number}', { number: i + 1 })}{i === current && <Check size={16} />}</strong>
                <small>{clock(clip.start)} – {clock(clip.end)}</small>
              </span>
              <span>{Math.round(clip.end - clip.start)} {ui('giây')}</span>
            </button>
          </li>
        ))}
      </ol>
    </section>
  )
}

function missedWords(clip, wordIndexes) {
  const expected = clip.lines.flatMap(words)
  return [...new Set(wordIndexes.map((index) => expected[index]).filter(Boolean))]
}

// The due count and the review queue must resolve exactly the same clips,
// including cached scenes even when the source picker is on "all".
function availableExercises(localMovie, offset, bank, groups) {
  if (!localMovie && !groups.size) return bank.bundledExercises
  const available = new Map(bank.bundledExercises)
  function add(clip, movie, dialogue) {
    available.set(exerciseKey(clip, movie, dialogue), { clip, movie, dialogue })
  }
  function addScenes(rows, movie) {
    const whole = Boolean(movie?.youtube)
    const input = sceneInput(rows, whole)
    const plan = groups.get(segmentFingerprint(input.rows))
    if (!plan?.ranges?.length) return
    const limit = whole ? transcriptBatches(input.rows).length * 20 : 3
    for (const { clip } of sceneClips(input, plan.ranges, limit)) add(clip, movie, true)
  }
  if (localMovie) {
    for (const dialogue of [false, true])
      for (const clip of localClips(localMovie, offset, dialogue)) add(clip, localMovie, dialogue)
    if (groups.size) addScenes(captionRows(localMovie, offset), localMovie)
  }
  if (groups.size) {
    const films = new Map()
    for (const clip of bank.examples) {
      if (!films.has(clip.film)) films.set(clip.film, [])
      films.get(clip.film).push(clip)
    }
    for (const clips of films.values()) addScenes(filmRows(clips, filmAlignment), null)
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

const groupingKey = 'speakly-dialogue-scenes-v4'
function loadGroups() {
  try { return new Map(JSON.parse(localStorage.getItem(groupingKey)) || []) } catch { return new Map() }
}
function segmentFingerprint(rows) {
  // Cache only the numeric boundaries, not a copy of captions or credentials.
  let hash = 2166136261
  for (const row of rows) for (const c of JSON.stringify([row.track, row.index, row.start, row.end, row.text, row.turn]))
    hash = Math.imul(hash ^ c.charCodeAt(0), 16777619)
  return rows.length + ':' + (hash >>> 0).toString(36)
}

export function Dictation({ localMovie, offset, results, settings, open, preferredSource, ...props }) {
  const ui = useUiText()
  const { film: films, dictation } = useContent()
  const { examples, singles } = dictation
  const [source, setSource] = useState(preferredSource ?? (localMovie ? 'local' : 'all'))
  const [dialogue, change] = useState(
    () => !localMovie || localClips(localMovie, offset, true).length > 0,
  )
  const [mistakes, setMistakes] = useState(loadMistakes)
  const [selected, selectReview] = useState(null)
  const [mastered, setMastered] = useState(false)
  const movie = source === 'local' ? localMovie : null
  const originalFilm = useMemo(() => examples.filter((c) => source !== 'all' && c.film === +source), [examples, source])
  const rows = useMemo(() => movie ? captionRows(movie, offset) : filmRows(originalFilm, filmAlignment),
    [movie, offset, originalFilm])
  const whole = Boolean(movie?.youtube)
  const input = useMemo(() => sceneInput(rows, whole), [rows, whole])
  const batches = useMemo(() => whole ? transcriptBatches(input.rows) : [{from:0,end:input.rows.length}],
    [whole, input])
  const limit = whole ? batches.length * 20 : 3
  const eligible = useMemo(() => hasSceneWindow(input), [input])
  const audioAvailable = Boolean(movie?.media) || (!movie && originalFilm.length > 0)
  const fingerprint = useMemo(() => segmentFingerprint(input.rows), [input])
  const [groups, setGroups] = useState(loadGroups)
  const [selectedPlan, selectPlan] = useState('')
  const [sceneId, setSceneId] = useState(null)
  const sceneTarget = useRef(null)
  const exercise = useRef(null)
  const [groupState, setGroupState] = useState(null)
  const task = useRef(null)
  const activity = useRef(0)
  function markActivity() { activity.current++ }
  const ready = settings?.provider === 'gemini' && settings.confirmed && settings.key
  const busyGrouping = groupState?.fingerprint === fingerprint && groupState.status === 'busy'
  const canResume = (groups.get(fingerprint)?.done ?? 0) > 0 &&
    groups.get(fingerprint)?.done < batches.length
  const groupClips = useMemo(() => sceneClips(input, groups.get(fingerprint)?.ranges, limit)
    .map(({clip}) => clip).sort((a,b) => a.start-b.start), [groups, fingerprint, input, limit])
  const useSemantic = dialogue && selectedPlan === fingerprint && groupClips.length > 0
  // A later batch can add an earlier scene from its overlap. Pin the exercise
  // by its transcript identity, never by its position in the sorted list.
  const sceneIndex = useSemantic ? Math.max(0, groupClips.findIndex(c => c.semanticId === sceneId)) : -1
  useEffect(() => () => task.current?.abort(), [fingerprint, settings?.key, settings?.model, ready, movie?.media])
  useEffect(() => {
    try { localStorage.setItem(groupingKey, JSON.stringify([...groups].slice(-20))) } catch {}
  }, [groups])

  function activateScene(clip) {
    change(true)
    selectPlan(fingerprint)
    setSceneId(clip.semanticId)
    selectReview(null)
  }

  async function segment() {
    if (!eligible) return
    if (task.current && !task.current.signal.aborted) return
    if (groupClips.length) {
      if (!useSemantic) activateScene(groupClips[0])
      if (groups.get(fingerprint)?.done === batches.length) return
    }
    if (!ready) { open?.('ai'); return }
    const controller = new AbortController()
    task.current = controller
    const startedAt = activity.current
    let expired = false
    let timer
    try {
      const saved = groups.get(fingerprint)
      let ranges = saved?.done === batches.length ? [] : saved?.ranges ?? []
      for (let i = saved?.done === batches.length ? 0 : saved?.done ?? 0; i < batches.length; i++) {
        setGroupState({fingerprint,status:'busy',part:i+1,total:batches.length})
        timer = setTimeout(() => { expired = true; controller.abort() }, 70000)
        const batch = batches[i]
        const batchInput = whole ? sceneInput(input.rows.slice(batch.from,batch.end), true) : input
        const checked = await chooseScenes(settings, batchInput, controller.signal, audioAvailable && (async (clip, signal) => {
          const audio = await loadAudio(movie, clip, 0, signal)
          signal.throwIfAborted()
          // Downsample to 12kHz mono to keep uploads small; average source samples to reduce aliasing.
          const rate = 12000, from = Math.max(0, Math.round((clip.start-audio.origin)*audio.rate))
          const to = Math.min(audio.samples.length, Math.round((clip.end-audio.origin)*audio.rate))
          if (to-from < (sceneMin - .1)*audio.rate || (to-from)/audio.rate < clip.end-clip.start-.25) throw Error('incomplete_audio')
          const samples = new Float32Array(Math.floor((to-from)*rate/audio.rate))
          for (let i=0;i<samples.length;i++) {
            const a = from + Math.floor(i*audio.rate/rate), b = Math.min(to, from + Math.max(Math.floor(i*audio.rate/rate)+1,Math.floor((i+1)*audio.rate/rate)))
            let sum = 0
            for (let j=a;j<b;j++) sum += audio.samples[j]
            samples[i] = sum/(b-a)
          }
          const bytes = new Uint8Array(await wav([samples],rate).arrayBuffer())
          let str = ''
          for (let i=0;i<bytes.length;i+=8192) str += String.fromCharCode(...bytes.subarray(i,i+8192))
          return {mimeType:'audio/wav', data:btoa(str)}
        }), undefined, whole ? 20 : 3)
        clearTimeout(timer)
        if (controller.signal.aborted || task.current !== controller) return
        const globalRanges = checked.ranges.map(([a,b]) => [a+batch.from,b+batch.from])
        const merged = sceneClips(input,[...ranges,...globalRanges],limit)
        // Keep results selectable without taking over a newer exercise or draft.
        if (!ranges.length && merged.length && activity.current === startedAt) {
          activateScene(merged.reduce((a, b) => a.clip.start <= b.clip.start ? a : b).clip)
        }
        ranges = merged.map(x=>x.range)
        setGroups((old) => new Map([...old, [fingerprint, {ranges,done:i+1}]].slice(-20)))
      }
      setGroupState({ fingerprint, status: ranges.length ? 'ready' : 'empty' })
    } catch {
      if (task.current === controller && (!controller.signal.aborted || expired))
        setGroupState({ fingerprint, status: 'error' })
    } finally {
      clearTimeout(timer)
      if (task.current === controller) {
        task.current = null
        if (controller.signal.aborted && !expired)
          setGroupState((value) => value?.fingerprint === fingerprint && value.status === 'busy' ? null : value)
      }
    }
  }
  const pool = useMemo(
    () => useSemantic ? groupClips
      : movie ? localClips(movie, offset, dialogue)
        : (dialogue ? examples : singles).filter((d) => source === 'all' || d.film === +source),
    [movie, offset, source, dialogue, singles, examples, useSemantic, groupClips],
  )
  const exercises = useMemo(() => availableExercises(localMovie, offset, dictation, groups),
    [localMovie, offset, dictation, groups])
  const review = exercises.get(selected)
  const reviewMistake = mistakes.find(({ key }) => key === selected)
  const current = review ? groupClips.findIndex(c => c.semanticId === review.clip.semanticId) : sceneIndex
  function showList() {
    sceneTarget.current?.focus({ preventScroll: true })
    sceneTarget.current?.scrollIntoView({ block: 'center' })
  }
  function pickScene(clip, i) {
    if (i !== current) activateScene(clip)
    requestAnimationFrame(() => {
      exercise.current?.focus({ preventScroll: true })
      exercise.current?.scrollIntoView({ block: 'start' })
    })
  }
  const sceneNav = groupClips.length ? { current, total: groupClips.length, exercise, showList } : null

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
    markActivity()
    const entry = exercises.get(key)
    if (entry?.clip.semanticId) setSource(entry.movie ? 'local' : String(entry.clip.film))
    selectReview(key)
    setMastered(false)
    window.scrollTo(0, 0)
  }

  const average = results.length
    ? Math.round(results.reduce((sum, r) => sum + r.score, 0) / results.length)
    : null
  // On a YouTube import, keep scene selection next to the video even when
  // the options rail moves below the exercise. Never request AI on import.
  const segmentation = (
    <div className="dictSegmentation">
      {source !== 'all' && <small>{ui('Mỗi cảnh dài 10–30 giây.')}</small>}
      <button className="bordered" disabled={!eligible ||
          busyGrouping}
        onClick={useSemantic ? () => { selectPlan(''); selectReview(null) } : segment}>
        {busyGrouping ? ui('Đang quét phần {part}/{total}…', { part: groupState.part, total: groupState.total }) :
          ui(useSemantic ? 'Dùng đoạn gốc' : canResume ? 'Quét tiếp phụ đề' : 'Chia đoạn bằng AI')}
      </button>
      {busyGrouping && whole && <button className="bordered" onClick={() => task.current?.abort()}>{ui('Dừng quét')}</button>}
      {!busyGrouping && useSemantic && canResume && <button className="bordered" onClick={segment}>{ui('Quét tiếp phụ đề')}</button>}
      <small>
        {source === 'all' ? ui('Chọn một bộ phim hoặc video để chia đoạn.') :
          !eligible ? ui('Chưa có cảnh hội thoại liên tục từ 10 giây. Các đoạn gốc vẫn dùng được.') :
          audioAvailable ? ui('Gemini đọc phụ đề và nghe thử các đoạn dự kiến để lọc bỏ nhạc, tạp âm.') :
          ui('YouTube: chỉ lọc theo phụ đề, chưa kiểm tra được nhạc và tạp âm.')}
      </small>
      {whole && eligible && <small>{ui('Quét phụ đề theo từng phần (tối đa 20.000 từ). Cảnh tìm được hiện ngay sau mỗi phần.')}</small>}
      {!whole && input.rows.length < rows.length &&
        <small>{ui('Chỉ phân tích phần đầu nguồn đã nhập.')}</small>}
      {groupState?.fingerprint === fingerprint && groupState.status === 'empty' &&
        <small role="status">{ui('Chưa tìm thấy cảnh phù hợp trong khoảng 10–30 giây.')}</small>}
      {groupState?.fingerprint === fingerprint && groupState.status === 'error' &&
        <small role="alert">{ui(canResume ? 'Đã tạm dừng quét. Kết quả đã tìm vẫn còn; bạn có thể quét tiếp.' :
          'Chưa chia lại được. Speakly vẫn giữ các đoạn gốc; bạn có thể thử lại.')}</small>}
    </div>
  )
  return (
    <div className="grid dictation">
      {whole && <section className="card videoScenes" aria-label={ui('Chia đoạn để nghe chép')}>
        {segmentation}
      </section>}
      {review ? (
        <Round
          key={selected}
          {...props}
          {...review}
          review={reviewMistake ?? { wordIndexes: [] }}
          next={() => selectReview(null)}
          onGrade={onGrade}
          sceneNav={sceneNav}
          markActivity={markActivity}
        />
      ) : (
        <Deck key={source + '-' + dialogue + '-' + (useSemantic ? fingerprint : 'original')}
          scene={groupClips[sceneIndex]}
          nextScene={() => setSceneId(groupClips[(sceneIndex + 1) % groupClips.length].semanticId)}
          {...{ pool, movie, dialogue, onGrade, sceneNav, markActivity, ...props }} />
      )}
      <aside>
        {sceneNav && <SceneList clips={groupClips} current={current} onPick={pickScene} target={sceneTarget} />}
        <section className="card dictOptions">
          <h2>
            <SlidersHorizontal />
            {ui("Tùy chọn bài nghe")}
          </h2>
          <label htmlFor="library">{ui("Nguồn âm thanh")}</label>
          <Select wrapperClassName="sourceSelect"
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
          </Select>
          <span>{ui("Kiểu luyện")}</span>
          <div className="modes">
            {['Hội thoại', 'Một câu'].map((label, i) => (
              <button
                key={i}
                aria-pressed={dialogue === !i}
                onClick={() => {
                  markActivity()
                  change(!i)
                  selectReview(null)
                }}
              >
                {ui(label)}
              </button>
            ))}
          </div>
          {!whole && segmentation}
          {useSemantic ? (
            <button type="button" className="dictSceneLink" aria-controls="dictScenes" onClick={showList}>
              <ListVideo />
              {ui('{count} đoạn · Theo thứ tự lời thoại', { count: pool.length })}
            </button>
          ) : (
            <p><Shuffle size={16} />{ui('{count} đoạn · Thứ tự ngẫu nhiên', { count: pool.length })}</p>
          )}
        </section>
        <MistakeReview {...{ mistakes, exercises, selected, onReview, mastered }} />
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
