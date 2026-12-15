import { builtinId } from './builtinIds'
import { useUiText } from './UiLanguage.jsx'
import { practiceId } from './libraryStore'
import { CardButton } from './CardButton'
import React, { useEffect, useState, useMemo, useRef } from 'react'
import {
  Music,
  FileText,
  ShieldCheck,
  Clapperboard,
  ChevronDown,
  Search,
  ArrowLeft,
  ArrowRight,
  Pause,
  Volume2,
  Repeat,
  Download,
  SlidersHorizontal,
  RotateCcw,
  LoaderCircle,
  ExternalLink,
  Plus,
  Minus,
} from 'lucide-react'
import { YouTubePlayer } from './YouTube.jsx'
import { WatchShelf } from './WatchShelf'
import { useContent } from './Curriculum'
import { clock, parseSubs, align, joinFragments } from './subtitles'
import { openMedia, loadAudio, slice } from './movieAudio'
import './cinema.css'

export function FilmImport({ onImport }) {
  const ui = useUiText()
  const [source, setSource] = useState(null)
  const [persist, keep] = useState(false)
  const [join, setJoin] = useState(false)
  const [subtitle, setSubtitle] = useState(null)
  const [busy, setBusy] = useState(false)
  const [error, fail] = useState('')
  const active = useRef(true)
  useEffect(
    () => () => {
      active.current = false
    },
    [],
  )
  async function submit(e) {
    e.preventDefault()
    setBusy(true)
    fail('')
    try {
      if (subtitle.size > 5000000) throw Error('Vui lòng chọn phụ đề nhỏ hơn 5 MB.')
      const parsed = parseSubs(await subtitle.text())
      const cues = join ? joinFragments(parsed) : parsed
      const id = await practiceId(['file', source.name, source.size, source.lastModified], cues)
      const media = await openMedia(source)
      if (!active.current) {
        media.close?.()
        return
      }
      onImport({ id, title: source.name.replace(/\.[^.]+$/, ''), cues, media, file: source }, persist)
    } catch (err) {
      fail(err.message)
      setBusy(false)
    }
  }
  return (
    <form className="filmInput" onSubmit={submit}>
      <p>{ui("Chọn hai tệp của cùng một bản phim mà bạn có quyền sử dụng. Speakly chỉ phát âm thanh.")}</p>
      {[
        [
          Music,
          'Phim hoặc âm thanh',
          source,
          setSource,
          'video/*,audio/*,.mkv,.m4a',
          'MP4, MP3, WAV hoặc định dạng máy hỗ trợ',
        ],
        [FileText, 'Phụ đề tiếng Anh', subtitle, setSubtitle, '.srt,.vtt', 'SRT hoặc WebVTT · UTF-8'],
      ].map(([Icon, name, file, set, accept, help]) => (
        <label key={name}>
          <Icon />
          <span>
            {ui(name)}
            <small>{file?.name || ui(help)}</small>
          </span>
          <Plus />
          <input
            type="file"
            aria-label={ui(name)}
            required
            accept={accept}
            disabled={busy}
            onChange={(e) => set(e.target.files[0] || null)}
          />
        </label>
      ))}
      <label className="merge">
        <input
          type="checkbox"
          checked={join}
          disabled={busy}
          onChange={(e) => setJoin(e.target.checked)}
        />
        {ui("Ghép các dòng phụ đề liền nhau khi câu chưa kết thúc")}
      </label>
      <label className="merge">
        <input type="checkbox" checked={persist} onChange={(e) => keep(e.target.checked)} />
        {ui("Lưu vào thư viện trên thiết bị")}
      </label>
      <p className="privacy">
        <ShieldCheck />
        {ui("Tệp được xử lý tại máy. Khi lưu, trình duyệt giữ bản sao tệp và phụ đề. Nếu không lưu, bài chỉ tồn tại trong phiên này.")}
      </p>
      {error && (
        <div className="error" role="alert">
          {error}
        </div>
      )}
      <button className="primary" disabled={!source || !subtitle || busy}>
        {busy ? (
          <>
            <LoaderCircle className="spin" />
            {ui("Đang đọc tệp…")}
          </>
        ) : (
          ui("Tạo bài luyện")
        )}
      </button>
    </form>
  )
}

function Timeline({ audio, bounds, setBounds, reset }) {
  const ui = useUiText()
  const { samples, rate, origin } = audio
  const [start, end] = bounds,
    limit = audio.limit ?? origin + samples.length / rate
  const bars = useMemo(() => {
    if (!samples) return []
    const data = Array.from({ length: 108 }, (_, i) => {
      let peak = 0
      for (let k = Math.floor((samples.length * i) / 108); k < (samples.length * (i + 1)) / 108; k += 3)
        peak = Math.max(peak, Math.abs(samples[k]))
      return Math.sqrt(peak)
    })
    const max = Math.max(0.001, ...data)
    return data.map((v) => 4 + (v / max) * 42)
  }, [samples])
  const change = (edge, n) => {
    if (edge === 0) setBounds([Math.max(origin, Math.min(n, end - 0.06)), end])
    else setBounds([start, Math.min(limit, Math.max(n, start + 0.06))])
  }
  return (
    <div className="timeline">
      <div className="peaks" aria-hidden="true">
        {bars.map((v, i) => {
          const at = origin + ((i + 0.5) / bars.length) * (limit - origin)
          return <i key={i} className={at >= start && at < end ? 'in' : ''} style={{ height: v }} />
        })}
      </div>
      {['Đầu', 'Cuối'].map((edge, i) => (
        <div key={edge} className="edge">
          <span>{edge}</span>
          <button aria-label={edge + ' sớm hơn'} onClick={() => change(i, bounds[i] - 0.05)}>
            <Minus />
          </button>
          <input
            type="range"
            aria-label={'Mốc ' + edge.toLowerCase()}
            min={origin}
            max={limit}
            step=".01"
            value={bounds[i]}
            onChange={(e) => change(i, +e.target.value)}
          />
          <button aria-label={edge + ' muộn hơn'} onClick={() => change(i, bounds[i] + 0.05)}>
            <Plus />
          </button>
          <time>{clock(bounds[i], true)}</time>
        </div>
      ))}
      <button className="revert" onClick={reset}>
        <RotateCcw />
        {ui("Đặt lại mốc")}
      </button>
    </div>
  )
}
function Line({
  audio,
  youtube,
  paused,
  cue,
  position,
  move,
  total,
  mode,
  setMode,
  Practice,
  settings,
  open,
  onRecord,
  listen,
  off,
  playing,
  rate,
  setRate,
}) {
  const ui = useUiText()
  const { offset, index } = position
  const words = useMemo(
    () =>
      youtube
        ? cue.words.map((w) => ({ ...w, start: w.start + offset, end: w.end + offset }))
        : align(cue.words, audio, offset),
    [cue, audio, offset],
  )
  const last = words.length - 1
  const suggested = cue.phrase ?? [0, Math.min(2, last)]
  const [selection, select] = useState(null)
  const [anchor, pick] = useState(null)
  const [trim, adjust] = useState(null)
  const [edit, editing] = useState(false)
  const [loop, repeat] = useState(false)
  const [left, right] =
    selection ?? (mode === 0 ? [0, last] : mode === 1 ? suggested : [suggested[0], suggested[0]])
  const estimated = cue.split || (mode !== 0 && words.slice(left, right + 1).some((w) => w.estimated))
  const pad = mode === 0 ? 0.06 : 0.018
  const start = Math.max(audio.origin, words[left].start - pad)
  const end = Math.min(
    words[right].end + pad,
    audio.limit ?? audio.origin + audio.samples.length / audio.rate,
  )
  const [from, to] = trim ?? [start, end]
  const target = words
    .slice(left, right + 1)
    .map((w) => w.word)
    .join(' ')
  const reference = useMemo(
    () => (to > from && !youtube ? slice(audio, from, to) : null),
    [audio, from, to],
  )
  const url = useMemo(() => (reference ? URL.createObjectURL(reference) : null), [reference])
  useEffect(
    () => () => {
      if (url) URL.revokeObjectURL(url)
    },
    [url],
  )
  function change(next, range = null) {
    off()
    select(range)
    pick(null)
    adjust(null)
    setMode(next)
  }
  function hit(i) {
    if (mode !== 1) {
      change(2, [i, i])
      return
    }
    if (anchor === null) {
      change(1, [i, i])
      pick(i)
    } else change(1, [Math.min(anchor, i), Math.max(anchor, i)])
  }
  const message =
    mode === 0
      ? 'Chạm vào một từ để luyện riêng.'
      : mode === 1
        ? anchor === null
          ? 'Chọn từ đầu và từ cuối của cụm muốn luyện.'
          : 'Chọn thêm từ cuối để hoàn tất cụm từ.'
        : 'Chọn một từ trong câu để luyện.'
  return (
    <Practice
      key={mode + '-' + left + '-' + right}
      {...{ settings, open, onRecord, listen, off, playing, rate, reference }}
      sample={target}
    >
      {({ blocked, practice }) => (
        <>
          <div className="lineStudio" data-guide-key={[mode, left, right].join(':')}>
            <div className="modes">
              {['Câu', 'Cụm từ', 'Từ'].map((label, i) => (
                <button
                  key={i}
                  disabled={blocked || (i === 1 && !last)}
                  onClick={() => change(i)}
                  aria-pressed={mode === i}
                >
                  {ui(label)}
                </button>
              ))}
            </div>
            <h3 lang="en" className={'sentence ' + (cue.text.length > 56 ? 'long' : '')}>
              {words.map(({ word }, i) => (
                <React.Fragment key={i}>
                  {i > 0 ? ' ' : ''}
                  <button
                    className="word"
                    aria-pressed={i >= left && i <= right}
                    disabled={blocked}
                    onClick={() => hit(i)}
                  >
                    {word}
                  </button>
                </React.Fragment>
              ))}
            </h3>
            {cue.vi && <p className="translation">{cue.vi}</p>}
            <p className="modeHelp">{ui(message)}</p>
            <CardButton
              key={target}
              front={target}
              back={mode === 0 ? cue.vi : null}
              example={mode !== 0 ? cue.text : null}
              source="Theo phim"
            />
            {youtube ? (
              <YouTubePlayer
                id={youtube}
                {...{ from, to, rate, setRate, off }}
                disabled={blocked || paused || !!playing}
              />
            ) : (
              <div className="tools">
                <button
                  className="sample"
                  disabled={blocked || !url}
                  onClick={() => listen('movie', '', url, rate, loop)}
                >
                  {playing === 'movie' ? <Pause /> : <Volume2 />}
                  {playing === 'movie' ? ui("Dừng phát") : ui("Nghe thoại gốc")}
                </button>
                <label className="rate">
                  {rate}x<ChevronDown size={14} />
                  <select
                    aria-label={ui("Tốc độ nghe")}
                    disabled={blocked}
                    value={rate}
                    onChange={(e) => {
                      off()
                      setRate(+e.target.value)
                    }}
                  >
                    {[0.5, 0.75, 1, 1.25].map((v) => (
                      <option key={v} value={v}>
                        {v}x
                      </option>
                    ))}
                  </select>
                </label>
                <button
                  aria-pressed={loop}
                  title={ui("Lặp lại")}
                  aria-label={ui("Lặp lại")}
                  className="bordered mini"
                  disabled={blocked}
                  onClick={() => {
                    off()
                    repeat(!loop)
                  }}
                >
                  <Repeat />
                </button>
                {url && (
                  <a
                    className="bordered mini"
                    href={url}
                    download={'Speakly-' + (index + 1) + '-' + (left + 1) + '-' + (right + 1) + '.wav'}
                    title={ui("Tải đoạn WAV")}
                    aria-label={ui("Tải đoạn WAV")}
                  >
                    <Download />
                  </a>
                )}
              </div>
            )}
            <button
              className="editCut"
              disabled={blocked}
              aria-expanded={edit}
              onClick={() => editing(!edit)}
            >
              <SlidersHorizontal />
              {estimated && !trim ? ui("Mốc ước lượng ·") : ''}{ui("Chỉnh đoạn ·")}{' '}
              {Math.max(0, to - from).toFixed(2)}s
            </button>
            {edit && !blocked && (url || youtube) && (
              <Timeline
                audio={audio}
                bounds={[from, to]}
                setBounds={(range) => {
                  off()
                  adjust(range)
                }}
                reset={() => {
                  off()
                  adjust(null)
                }}
              />
            )}
            {url || youtube ? (
              practice
            ) : (
              <p className="error">{ui("Đoạn này nằm ngoài tệp. Chỉnh độ lệch phụ đề để nghe.")}</p>
            )}
          </div>
          <div className="foot row">
            <button disabled={blocked || index === 0} onClick={() => move(index - 1)}>
              <ArrowLeft />
              {ui("Câu trước")}
            </button>
            <span>
              {index + 1} / {total}
            </span>
            <button
              className="primary"
              disabled={blocked}
              onClick={() => move(index + 1 === total ? 0 : index + 1)}
            >
              {index + 1 === total ? ui("Từ đầu") : ui("Câu tiếp")}
              <ArrowRight />
            </button>
          </div>
        </>
      )}
    </Practice>
  )
}

function Scene({ movie, cue, position, ...props }) {
  const ui = useUiText()
  const [audio, setAudio] = useState(null)
  const [error, fail] = useState('')
  useEffect(() => {
    if (movie.youtube) return
    const controller = new AbortController()
    loadAudio(movie, cue, position.offset, controller.signal)
      .then((result) => {
        if (!controller.signal.aborted) setAudio(result)
      })
      .catch((err) => {
        if (!controller.signal.aborted) fail(err.message)
      })
    return () => controller.abort()
  }, [movie, cue, position.offset])
  if (movie.youtube) {
    const origin = Math.max(0, cue.start + position.offset - 1.5),
      limit = cue.end + position.offset + 1.5
    return cue.end + position.offset <= 0 ? (
      <p className="error">{ui("Hãy chỉnh độ lệch phụ đề.")}</p>
    ) : (
      <Line
        {...props}
        {...{ position, cue }}
        youtube={movie.youtube}
        audio={{ origin, limit }}
        total={movie.cues.length}
      />
    )
  }
  return audio ? (
    <Line {...props} {...{ position, cue, audio }} total={movie.cues.length} />
  ) : (
    <div className="loading">
      {error ? (
        <p className="error" role="alert">
          {error}
        </p>
      ) : (
        <>
          <LoaderCircle className="spin" />
          {ui("Đang tách âm thanh…")}
        </>
      )}
    </div>
  )
}
function Transcript({ movie, index, move, offset, shift, onDictation }) {
  const ui = useUiText()
  const [search, query] = useState('')
  const [input, edit] = useState(offset)
  const matches = useMemo(
    () =>
      movie.cues
        .map((cue, i) => ({ ...cue, i }))
        .filter((c) => c.text.toLowerCase().includes(search.toLowerCase().trim())),
    [movie, search],
  )
  const [page, setPage] = useState(Math.floor(index / 40))
  const active = useRef()
  useEffect(() => {
    const place = matches.findIndex((m) => m.i === index)
    if (place !== -1) setPage(Math.floor(place / 40))
  }, [index, matches])
  useEffect(() => {
    const el = active.current
    if (el) {
      const parent = el.parentElement
      if (
        el.offsetTop < parent.scrollTop ||
        el.offsetTop + el.clientHeight > parent.scrollTop + parent.clientHeight
      )
        parent.scrollTop = el.offsetTop - 100
    }
  }, [index, page, matches])
  return (
    <aside className="transcript card">
      <div className="row">
        <h2>{ui("Lời thoại")}</h2>
        <small>{matches.length} {ui("câu")}</small>
      </div>
      {onDictation && <button className="bordered" onClick={onDictation}>{ui("Chia đoạn để nghe chép")}</button>}
      <label className="search">
        <Search size={17} />
        <input
          type="search"
          value={search}
          aria-label={ui("Tìm lời thoại")}
          placeholder={ui("Tìm từ hoặc cụm từ…")}
          onChange={(e) => {
            query(e.target.value)
            setPage(0)
          }}
        />
      </label>
      {(movie.media || movie.youtube) && (
        <form
          className="shift"
          onSubmit={(e) => {
            e.preventDefault()
            shift(+input)
          }}
        >
          <label>
            {ui("Độ lệch (giây)")}
            <input
              aria-label={ui("Độ lệch phụ đề")}
              type="number"
              step=".01"
              min="-36000"
              max="36000"
              value={input}
              required
              onChange={(e) => edit(e.target.value)}
            />
          </label>
          <button>{ui("Áp dụng")}</button>
        </form>
      )}
      <div className="lines">
        {matches.slice(page * 40, page * 40 + 40).map((c) => (
          <button
            ref={index === c.i ? active : null}
            className={index === c.i ? 'chosen' : ''}
            aria-current={index === c.i ? 'true' : undefined}
            onClick={() => move(c.i)}
            key={c.i}
          >
            <time>{clock(c.start + offset)}</time>
            <span lang="en">{c.text}</span>
          </button>
        ))}
        {!matches.length && <p>{ui("Không tìm thấy lời thoại.")}</p>}
      </div>
      {matches.length > 40 && (
        <div className="row pages">
          <button disabled={!page} onClick={() => setPage(page - 1)}>
            <ArrowLeft />
            {ui("Trước")}
          </button>
          {page + 1}/{Math.ceil(matches.length / 40)}
          <button disabled={(page + 1) * 40 >= matches.length} onClick={() => setPage(page + 1)}>
            Sau
            <ArrowRight />
          </button>
        </div>
      )}
      {movie.source && (
        <a target="_blank" rel="noreferrer" href={movie.source}>
          Nguồn phim ·{' '}
          {movie.sourceLabel || (movie.year >= 2000 ? 'Blender Foundation' : 'Internet Archive')}{' '}
          <ExternalLink size={14} />
        </a>
      )}
    </aside>
  )
}
export function Cinema({ localMovie, position: savedPosition, setPosition, onDictation, ...props }) {
  const ui = useUiText()
  const [mode, setMode] = useState(0)
  const { film: films } = useContent()
  const filmKey = (film, slot) => film.catalogId ?? builtinId('film', film, slot)
  const requested = savedPosition.movie
  // Pin the cues in use, but resolve their stable ID against the latest picker.
  const snapshot = savedPosition.snapshot
  const slot = requested === -1 && localMovie ? -1
    : snapshot ? Math.max(0, films.findIndex((film, index) =>
      filmKey(film, index) === filmKey(snapshot, requested)))
    : films[requested] ? requested : 0
  const movie = slot === -1 ? localMovie
    : snapshot && filmKey(films[slot], slot) === filmKey(snapshot, requested)
      ? snapshot : films[slot]
  const position = {
    ...savedPosition,
    movie: slot,
    index: movie.cues[savedPosition.index] ? savedPosition.index : 0,
  }
  const cue = movie.cues[position.index]
  function move(index) {
    if (index !== position.index && movie.cues[index]) setPosition({ ...position, snapshot: slot < 0 ? undefined : movie, index })
    if (window.innerWidth <= 900) window.scrollTo({ top: 0, behavior: 'smooth' })
  }
  return (
    <>
    <WatchShelf />
    <div className="grid cinema">
      <section className="training card" onClickCapture={(e) => {
        if (slot >= 0 && !savedPosition.snapshot && !e.target.closest('.filmSelect')) {
          setPosition({ ...position, snapshot: movie })
        }
      }}>
        <div className="filmHero">
          <img src="/cinema.svg" alt="" />
          <div className="filmLabel">
            <Clapperboard size={15} />{' '}
            {movie.year
              ? (movie.license
                  ? movie.license + ' · '
                  : movie.year >= 2000
                    ? 'Blender · CC BY · '
                    : 'Phim kinh điển · ') + movie.year
              : movie.youtube
                ? movie.captionSource === 'supadata'
                  ? ui("Phụ đề YouTube")
                  : movie.generated
                  ? ui("Phụ đề Gemini")
                  : ui("Phụ đề của bạn")
                : ui("Tệp của bạn")}
          </div>
          <label className="filmSelect">
            <span>{movie.title}</span>
            <ChevronDown />
            <select
              aria-label={ui("Chọn phim")}
              value={position.movie}
              onChange={(e) => {
                const slot = +e.target.value
                setPosition({ movie: slot, snapshot: films[slot], index: 0, offset: 0 })
              }}
            >
              {films.map((film, i) => (
                <option value={i} key={i}>
                  {film.title} ({film.year})
                </option>
              ))}
              {localMovie && <option value="-1">{localMovie.title}</option>}
            </select>
          </label>
        </div>
        <Scene
          key={[movie.id, position.movie, position.index, position.offset].join('-')}
          {...props}
          {...{ movie, cue, position, mode, setMode, move }}
        />
      </section>
      <Transcript
        key={movie.id ?? position.movie}
        movie={movie}
        index={position.index}
        offset={position.offset}
        onDictation={onDictation && (() => onDictation(slot))}
        move={move}
        shift={(v) => setPosition({ ...position, offset: v })}
      />
    </div>
    </>
  )
}
