import { useUiText } from './UiLanguage.jsx'
import React, { useEffect, useRef, useState } from 'react'
import {
  Check,
  Eye,
  EyeOff,
  Headphones,
  Languages,
  Music2,
  Play,
  RotateCcw,
  Square,
  Volume2,
} from 'lucide-react'
import { CardButton } from './CardButton'
import { lineStarts, melodyAudio } from './songAudio'
import { useContent } from './Curriculum'
import './songs.css'

const modes = ['Xem lời', 'Tự nhớ', 'Điền từ']

function Playlist({ song, openSong, testing }) {
  const ui = useUiText()
  const { song: songs } = useContent()
  const label = (item) => (item === song && testing ? item.topic : item.title)
  return (
    <>
      <label className="songPicker">
        <Music2 aria-hidden="true" />
        <select
          aria-label={ui("Chọn bài hát")}
          value={song.id}
          onChange={(e) => openSong(e.target.value)}
        >
          {songs.map((item) => (
            <option key={item.id} value={item.id}>
              {item.level} · {label(item)}
            </option>
          ))}
        </select>
      </label>
      <aside className="card songList" aria-label={ui("Danh sách bài hát")}>
        <h2>{ui("Chọn bài hát")}</h2>
        {songs.map((item) => {
          const Icon = item.audio ? Headphones : Music2
          return (
            <button
              key={item.id}
              aria-current={song === item ? 'true' : undefined}
              onClick={() => {
                if (item !== song) openSong(item.id)
              }}
            >
              <Icon aria-hidden="true" />
              <span>
                <strong>{label(item)}</strong>
                <small>
                  {item.level} · {item.audio ? ui("Có giọng hát") : ui("Giai điệu không lời")}
                </small>
              </span>
            </button>
          )
        })}
      </aside>
    </>
  )
}

function SongPhrases({ song }) {
  const ui = useUiText()
  return (
    <section className="card songPhrases">
      <h2>{ui("Cụm từ và cách dùng")}</h2>
      {song.phrases.map(({ en, vi }) => {
        const example = song.lines.find((l) =>
          l.en.toLowerCase().includes(en.split('...')[0].toLowerCase().trim()),
        )
        return (
          <div key={en}>
            <span>
              <strong lang="en">{en}</strong> {vi}
            </span>
            <CardButton
              front={en}
              back={vi}
              example={example?.en}
              source={ui('Bài hát') + ' · ' + song.title}
            />
          </div>
        )
      })}
      <p>
        <strong>{ui("Đến lượt bạn:")}</strong> {song.promptVI}
      </p>
    </section>
  )
}

export function Songs({ listen, playing, off, openSong }) {
  const ui = useUiText()
  const { song: songs } = useContent()
  const [, id, number] = location.hash.split('/')
  const song = songs.find((item) => item.id === id) || songs[0]
  const { lines, audio, cloze } = song
  const initial = id === song.id && lines[number - 1] ? number - 1 : 0
  const [line, setLine] = useState(initial)
  const [speed, setSpeed] = useState(1)
  const [mode, setMode] = useState(0)
  const [translated, translate] = useState(true)
  const [answers, answer] = useState({})
  const [revealed, reveal] = useState({})
  const activeLine = useRef(null)
  const melodyUrl = useRef(null)
  const starts = lineStarts(song)
  const correct = cloze.filter((q) => q.answer === answers[q.lineIndex]).length
  const full = playing === 'song'

  useEffect(
    () => () => {
      if (melodyUrl.current) URL.revokeObjectURL(melodyUrl.current)
    },
    [],
  )
  useEffect(() => {
    if (initial) activeLine.current?.scrollIntoView({ block: 'nearest' })
  }, [initial])
  useEffect(() => {
    if (full && mode !== 2) activeLine.current?.scrollIntoView({ block: 'nearest' })
  }, [full, line, mode])

  function play(index) {
    if (!audio && !melodyUrl.current) melodyUrl.current = URL.createObjectURL(melodyAudio(song))
    const url = audio ? '/audio/songs/' + audio.file : melodyUrl.current
    if (index == null) {
      setLine(0)
      listen('song', '', url, speed, false, {
        onTime: (time) => setLine(starts.findLastIndex((start) => start <= time)),
      })
    } else {
      setLine(index)
      listen('line-' + index, '', url, speed, false, { from: starts[index], to: starts[index + 1] })
    }
  }

  return (
    <div className="grid songLayout" data-guide-key={[song.id, mode, line, correct].join(':')}>
      <Playlist song={song} openSong={openSong} testing={mode !== 0} />
      <div className="songMain">
        <section className="card songLesson" aria-label={ui("Luyện bài hát")}>
          <div className="songBanner">
            <span className="songRecord" aria-hidden="true" />
            <div>
              <p>
                {song.level} · {audio ? ui("Trích đoạn có giọng hát") : ui("Giai điệu không lời")}
              </p>
              <h2 lang={mode ? 'vi' : 'en'}>{mode ? song.topic : song.title}</h2>
              <div className="songTransport">
                <button className="primary" onClick={() => (full ? off() : play())}>
                  {full ? <Square /> : <Play />}
                  {full ? ui("Dừng phát") : audio ? ui("Nghe đoạn hát") : ui("Nghe giai điệu")}
                </button>
                <select
                  aria-label={ui("Tốc độ nghe")}
                  value={speed}
                  onChange={(e) => {
                    off()
                    setSpeed(Number(e.target.value))
                  }}
                >
                  <option value="0.8">0,8×</option>
                  <option value="1">1×</option>
                  <option value="1.2">1,2×</option>
                </select>
              </div>
            </div>
          </div>
          <div className="songModes">
            {modes.map((label, i) => (
              <button
                key={label}
                aria-pressed={mode === i}
                onClick={() => {
                  if (i === mode) return
                  off()
                  reveal({})
                  setMode(i)
                }}
              >
                {ui(label)}
              </button>
            ))}
            <button aria-pressed={translated} onClick={() => translate(!translated)}>
              <Languages aria-hidden="true" />
              {ui("Tiếng Việt")}
            </button>
          </div>
          <p className="songHelp">
            {mode === 2
              ? ui("Nghe và chọn từ còn thiếu.")
              : mode === 1
                ? ui("Thử hát lại rồi mở từng dòng để kiểm tra.")
                : audio
                  ? ui("Bấm nút phát ở mỗi dòng để nghe riêng câu hát.")
                  : ui("Hát theo giai điệu hoặc nghe cách đọc từng dòng.")}
            {' '}{ui("Nút Đọc dùng giọng thiết bị.")}
          </p>
          <div className="songLines">
            {lines.map(({ en, vi }, i) => {
              const question = mode === 2 && cloze.find((q) => q.lineIndex === i)
              if (mode === 2 && !question) return null
              const right = question && answers[i] === question.answer
              const heard = playing === 'line-' + i
              const reading = playing === 'read-' + i
              const playLabel = audio ? 'Nghe câu hát {line}' : 'Nghe giai điệu dòng {line}'
              return (
                <div
                  className="songLine"
                  key={i}
                  aria-current={line === i ? 'true' : undefined}
                  ref={line === i ? activeLine : undefined}
                >
                  <button
                    className="songLinePlay"
                    aria-label={ui(heard ? 'Dừng dòng {line}' : playLabel, { line: i + 1 })}
                    onClick={() => play(i)}
                  >
                    {heard ? <Square /> : <Play />}
                  </button>
                  <div>
                    {(mode !== 1 || revealed[i]) && (
                      <p lang="en">
                        {question && !right ? en.replace(question.answer, '_____') : en}
                      </p>
                    )}
                    {translated && <p lang="vi">{vi}</p>}
                    {mode === 1 && (
                      <button
                        className="songReveal"
                        aria-expanded={!!revealed[i]}
                        onClick={() => reveal({ ...revealed, [i]: !revealed[i] })}
                      >
                        {revealed[i] ? <EyeOff /> : <Eye />}
                        {revealed[i] ? ui("Ẩn lời") : ui("Hiện lời")}
                        <span className="srOnly"> {ui('dòng {line}', { line: i + 1 })}</span>
                      </button>
                    )}
                  </div>
                  <button
                    className="songRead"
                    aria-label={ui(reading ? 'Dừng đọc dòng {line}' : 'Đọc dòng {line}', { line: i + 1 })}
                    onClick={() => {
                      setLine(i)
                      listen('read-' + i, en, null, speed)
                    }}
                  >
                    {reading ? <Square /> : <Volume2 />} {reading ? ui("Dừng") : ui("Đọc")}
                  </button>
                  {question && (
                    <div
                      className="songOptions"
                      role="group"
                      aria-label={ui('Điền từ dòng {line}', { line: i + 1 })}
                    >
                      {question.choices.map((word) => (
                        <button
                          key={word}
                          lang="en"
                          className="bordered"
                          aria-pressed={answers[i] === word}
                          disabled={right}
                          onClick={() => answer({ ...answers, [i]: word })}
                        >
                          {word}
                        </button>
                      ))}
                      <span role="status">
                        {right ? (
                          <>
                            <Check /> {ui("Đúng rồi!")}
                          </>
                        ) : answers[i] ? (
                          ui("Chưa đúng, thử lại nhé.")
                        ) : (
                          ''
                        )}
                      </span>
                    </div>
                  )}
                </div>
              )
            })}
          </div>
          {mode === 2 && (
            <div className="row songScore">
              <strong role="status">
                {ui('Đã điền đúng {correct}/{total} từ', { correct, total: cloze.length })}
              </strong>
              <button onClick={() => answer({})}>
                <RotateCcw /> {ui("Làm lại")}
              </button>
            </div>
          )}
          {audio && (
            <details className="filmCredits">
              <summary>{ui("Nguồn và giấy phép bản thu")}</summary>
              <p>{audio.credit}</p>
              <a href={audio.source} target="_blank" rel="noreferrer">
                {ui("Bản gốc trên Wikimedia Commons")}
              </a>
              {' · '}
              <a href={audio.licenseUrl} target="_blank" rel="noreferrer">
                {ui("Quyền sử dụng")}
              </a>
            </details>
          )}
        </section>
        {mode === 0 && <SongPhrases song={song} />}
      </div>
    </div>
  )
}
