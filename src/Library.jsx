import { useUiLanguage, useUiText } from './UiLanguage.jsx'
import { Select } from './Select.jsx'
import React, { useState, useMemo, useEffect, useRef } from 'react'
import {
  Search,
  Clapperboard,
  ChevronRight,
  FolderOpen,
  Trash2,
  Play,
  LoaderCircle,
  Files,
  LibraryBig,
  BookOpenText,
  ChevronDown,
  Music2,
  Check,
} from 'lucide-react'
import { useContent } from './Curriculum'
import { clock } from './subtitles'
import { matchFiles, readPair } from './batch'
import { catalog, addTitle, loadTitle, removeTitle, pairIdentity } from './libraryStore'

import { lazySection } from './lazySection.jsx'

const WorkVocabulary = lazySection(() => import('./WorkVocabulary.jsx'), 'WorkVocabulary')
let libraryFilters = { query: '', source: 'all', limit: 30 }
const folded = (s = '') =>
  s
    .toLowerCase()
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/đ/g, 'd')
    .replace(/[’‘]/g, "'")
    .replace(/[^\p{L}\p{N}']+/gu, ' ')
    .trim()
const fileSize = (n) => (n < 1048576 ? Math.ceil(n / 1024) + ' KB' : (n / 1048576).toFixed(1) + ' MB')
export function BatchImport({ onAdded, close }) {
  const ui = useUiText()
  const [selection, choose] = useState(null)
  const [busy, setBusy] = useState(false)
  const [progress, show] = useState(null)
  const [finished, finish] = useState(false)
  const active = useRef(true)
  useEffect(
    () => () => {
      active.current = false
    },
    [],
  )
  function pick(e) {
    choose(matchFiles(e.target.files))
    e.target.value = ''
    show(null)
  }
  async function save() {
    setBusy(true)
    let added = 0,
      errors = []
    for (const pair of selection.pairs) {
      if (!active.current) break
      try {
        const data = await readPair(pair)
        if (!active.current) break
        await addTitle({ ...data, id: await pairIdentity(pair) })
        added++
      } catch (err) {
        errors.push(
          pair.title +
            ' · ' +
            (err.name === 'ConstraintError'
              ? 'Bỏ qua bản trùng'
              : err.name === 'QuotaExceededError'
                ? 'Hết dung lượng'
                : err.message),
        )
      }
      show({ added, errors: [...errors] })
    }
    onAdded()
    finish(true)
    setBusy(false)
  }
  return (
    <div className="batchDialog">
      <p>
        Ghép tệp cùng thư mục theo tên, ví dụ <b>Episode 1.mp4</b> và <b>Episode 1.en.srt</b>. Ưu tiên
        phụ đề tiếng Anh.
      </p>
      {!busy && !finished && (
        <div className="batchPick">
          <label>
            <FolderOpen />
            {ui("Chọn thư mục")}
            <input type="file" aria-label={ui("Chọn thư mục")} webkitdirectory="" multiple onChange={pick} />
          </label>
          <label>
            <Files />
            {ui("Chọn nhiều tệp")}
            <input type="file" aria-label={ui("Chọn nhiều tệp")} multiple onChange={pick} />
          </label>
        </div>
      )}
      {selection && (
        <>
          <p>
            <strong>
              {selection.pairs.length} cặp ·{' '}
              {fileSize(selection.pairs.reduce((n, p) => n + p.source.size, 0))}
            </strong>
          </p>
          <div className="batchList">
            {selection.pairs.map((p, i) => (
              <div key={i}>
                <Check />
                {p.source.webkitRelativePath || p.title}
              </div>
            ))}
            {selection.unmatched.map((name, i) => (
              <p key={i}>{ui("Không ghép được ·")} {name}</p>
            ))}
          </div>
          {progress && (
            <p role="status">
              {ui("Đã lưu")} {progress.added}/{selection.pairs.length} nguồn. {progress.errors.join(' · ')}
            </p>
          )}
        </>
      )}
      <p>
        {ui("Bản sao tệp và lời thoại được lưu trong trình duyệt này. Xóa dữ liệu trang có thể làm mất bản sao. Hãy giữ tệp gốc.")}
      </p>
      {finished ? (
        <button className="primary" onClick={close}>
          Xong
        </button>
      ) : (
        <button disabled={!selection?.pairs.length || busy} className="primary" onClick={save}>
          {busy ? ui("Đang lưu…") : ui("Lưu vào thư viện")}
        </button>
      )}
    </div>
  )
}
export function Library({ revision, onLaunch, onDelete, onSentence, openSong, open }) {
  const ui = useUiText()
  const language = useUiLanguage()
  const { film: films, song: songs, topic: topics } = useContent()
  const builtins = useMemo(() => films.map((f, i) => ({ ...f, builtin: i, id: 'builtin' + i })), [films])
  const [list, setList] = useState([])
  const [busy, setBusy] = useState(false)
  const [error, fail] = useState('')
  const [filters, setFilters] = useState(libraryFilters)
  const [vocabularyOpen, setVocabularyOpen] = useState(false)
  const { query, source, limit } = filters
  const [deleting, deletion] = useState(false)
  const [confirm, ask] = useState('')
  const alive = useRef(true)
  function updateFilters(changes) {
    libraryFilters = { ...libraryFilters, ...changes }
    setFilters(libraryFilters)
  }
  useEffect(
    () => () => {
      alive.current = false
    },
    [],
  )
  useEffect(() => {
    let live = true
    catalog()
      .then((records) => {
        if (live) setList(records.sort((a, b) => b.added - a.added))
      })
      .catch(() => fail('Trình duyệt chưa cho phép lưu thư viện. Bài mẫu vẫn sử dụng được.'))
    return () => {
      live = false
    }
  }, [revision])
  const movies = useMemo(() => [...list, ...builtins], [list, builtins])
  const lookup = useMemo(
    () =>
      movies.map((item) => ({
        item,
        title: folded(item.title),
        lines: item.cues.map((c) => [folded(c.text), folded(c.vi ?? '')]),
      })),
    [movies],
  )
  const q = folded(query)
  const found = useMemo(() => {
    if (!q) return []
    const matches = []
    for (const { item, title, lines } of lookup) {
      if (source !== 'all' && item.id !== source) continue
      const wholeMovie = title.includes(q)
      item.cues.forEach((cue, index) => {
        if (wholeMovie || lines[index].some((line) => line.includes(q)))
          matches.push({
            item,
            index,
            text: cue.text,
            vi: cue.vi,
            start: cue.start,
          })
      })
    }
    if (source === 'all' || source === 'lessons')
      topics.forEach((t, i) => {
        const wholeTopic = folded(ui(t.name)).includes(q) || folded(t.name).includes(q)
        t.lines.forEach(([text, , vi], index) => {
          if (wholeTopic || folded(text).includes(q) || folded(vi).includes(q))
            matches.push({ lesson: i, index, text, vi })
        })
      })
    if (source === 'all' || source === 'songs')
      songs.forEach((song) => {
        const wholeSong = folded(song.title).includes(q) || folded(song.topic).includes(q)
        song.lines.forEach(({ en, vi }, index) => {
          if (wholeSong || folded(en).includes(q) || folded(vi).includes(q))
            matches.push({ song, index, text: en, vi })
        })
      })
    return matches
  }, [lookup, q, source, topics, songs, ui])
  async function launch(item, index = 0) {
    if (busy) return
    if (item.builtin != null) {
      onLaunch(null, item.builtin, index)
      return
    }
    setBusy(true)
    fail('')
    try {
      const ready = await loadTitle(item)
      if (alive.current) onLaunch(ready, -1, index)
      else ready.media?.close()
    } catch (e) {
      fail(e.message)
    } finally {
      setBusy(false)
    }
  }
  async function remove(item) {
    deletion(true)
    try {
      await removeTitle(item.id)
      onDelete(item.id)
      setList((prev) => prev.filter((x) => x.id !== item.id))
      if (libraryFilters.source === item.id) updateFilters({ source: 'all', limit: 30 })
      ask('')
    } catch {
      fail('Không thể xóa. Vui lòng thử lại.')
    } finally {
      deletion(false)
    }
  }
  return (
    <div className="libraryPage">
      <section className="workVocab">
        <button type="button" className="shelfEntry" aria-expanded={vocabularyOpen}
          aria-label={language === 'vi' ? 'Từ vựng theo chủ đề' : 'Vocabulary by topic'}
          aria-describedby="work-vocabulary-description"
          aria-controls="work-vocabulary-panel" style={{ margin: 0, justifyContent: 'flex-start' }}
          onClick={() => setVocabularyOpen(!vocabularyOpen)}>
          <BookOpenText aria-hidden="true" />
          <span>
            {language === 'vi' ? 'Từ vựng theo chủ đề' : 'Vocabulary by topic'}
            <small id="work-vocabulary-description">{language === 'vi'
              ? 'Giới thiệu, phỏng vấn, công nghệ và quản lý'
              : 'Introductions, interviews, technology and management'}</small>
          </span>
          <ChevronDown aria-hidden="true" style={{ marginLeft: 'auto', transform: vocabularyOpen ? 'rotate(180deg)' : undefined }} />
        </button>
        <div id="work-vocabulary-panel" hidden={!vocabularyOpen}>{vocabularyOpen && <WorkVocabulary />}</div>
      </section>
      <section className="card searchLibrary">
        <label>
          <Search />
          <input
            type="search"
            aria-label={ui("Tìm trong thư viện")}
            placeholder={ui("Tìm lời Anh, Việt, chủ đề, tên phim hoặc bài hát…")}
            value={query}
            onChange={(e) => updateFilters({ query: e.target.value, limit: 30 })}
          />
        </label>
        <Select
          value={source}
          onChange={(e) => updateFilters({ source: e.target.value, limit: 30 })}
          aria-label={ui("Lọc theo nguồn")}
        >
          <option value="all">{ui("Tất cả nguồn")}</option>
          <option value="lessons">{ui("Bài luyện nói")}</option>
          <option value="songs">{ui("Bài hát")}</option>
          {movies.map((m) => (
            <option key={m.id} value={m.id}>
              {m.title}
            </option>
          ))}
        </Select>
      </section>
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
      {busy && (
        <p className="preparing">
          <LoaderCircle className="spin" />
          {ui("Đang đọc âm thanh…")}
        </p>
      )}
      {q ? (
        <section className="card libraryResults">
          <h2>{found.length} {ui("kết quả")}</h2>
          {!found.length && <p>{ui("Thử từ ngắn hơn hoặc chọn tất cả nguồn.")}</p>}
          {found.slice(0, limit).map(({ item, index, text, vi, start, lesson, song }, i) => (
            <button
              className="searchMatch"
              key={i}
              disabled={busy}
              onClick={() => {
                if (song) openSong(song.id, index)
                else if (item) launch(item, index)
                else onSentence(lesson, index)
              }}
            >
              {song ? <Music2 /> : <Play />}
              <span>
                <small>
                  {song
                    ? song.title + ' · ' + ui('Dòng {line}', { line: index + 1 })
                    : item ? item.title + ' · ' + clock(start) : ui(topics[lesson].name)}
                </small>
                <span lang="en">{text}</span>
                {language === 'vi' && vi && <small lang="vi">{vi}</small>}
              </span>
              <ChevronRight />
            </button>
          ))}
          {found.length > limit && (
            <button className="bordered" onClick={() => updateFilters({ limit: limit + 30 })}>
              {ui("Xem thêm")}
            </button>
          )}
        </section>
      ) : source === 'songs' ? (
        <div className="sources">
          {songs.map((song) => (
            <button key={song.id} className="card libraryItem librarySong" onClick={() => openSong(song.id)}>
              <span className="libIcon"><Music2 /></span>
              <span>
                <strong lang="en">{song.title}</strong>
                <small>{song.level} · {song.audio ? ui("Trích đoạn có giọng hát") : ui("Giai điệu không lời")}</small>
              </span>
            </button>
          ))}
        </div>
      ) : (
        <>
          {source === 'all' && (
            <button className="card libraryItem librarySong" onClick={() => openSong(songs[0].id)}>
              <span className="libIcon"><Music2 /></span>
              <span>
                <strong>{ui("Học tiếng Anh qua bài hát")}</strong>
                <small>{ui('{count} bài · Nghe từng dòng, tự nhớ và điền từ', { count: songs.length })}</small>
              </span>
            </button>
          )}
          <div className="row libraryHeading">
            <h2>{ui("Nguồn học của bạn")}</h2>
            <button className="bordered" onClick={() => open('batch')}>
              <FolderOpen />
              {ui("Nhập hàng loạt")}
            </button>
          </div>
          {!list.length && (
            <section className="card libraryEmpty">
              <LibraryBig />
              <div>
                <strong>{ui("Lưu một lần, luyện nhiều lần")}</strong>
                <p>
                  {ui("Chọn “Lưu vào thư viện” khi thêm phim hoặc YouTube. Tìm một cụm từ để mở đúng câu trong bài luyện.")}
                </p>
              </div>
            </section>
          )}
          {source === 'lessons' && (
            <div className="sources">
              {topics.map((t, i) => (
                <button key={i} className="card libraryItem" onClick={() => onSentence(i, 0)}>
                  {ui(t.name)}
                  <ChevronRight />
                </button>
              ))}
            </div>
          )}
          {[list, builtins].map((group, g) => {
            const filtered = group.filter((m) => source === 'all' || source === m.id)
            return !filtered.length ? null : (
              <React.Fragment key={g}>
                {g === 1 && <h2>{ui("Phim có sẵn")}</h2>}
                <div className="sources">
                  {filtered.map((m) => (
                    <div className="card libraryItem" key={m.id}>
                      {confirm === m.id ? (
                        <div className="removeMovie">
                          <span>{ui('Xóa bản lưu “{title}”?', { title: m.title })}</span>
                          <button disabled={deleting} onClick={() => ask('')}>
                            {ui("Hủy")}
                          </button>
                          <button disabled={deleting} className="danger" onClick={() => remove(m)}>
                            {deleting ? ui("Đang xóa…") : ui("Xóa")}
                          </button>
                        </div>
                      ) : (
                        <>
                          <button className="openMovie" onClick={() => launch(m)} disabled={busy}>
                            <span className="libIcon">
                              <Clapperboard />
                            </span>
                            <span>
                              <strong>{m.title}</strong>
                              <small>
                                {m.youtube ? 'YouTube' : m.year || fileSize(m.bytes)} · {m.cues.length}{' '}
                                {ui("câu")}
                              </small>
                            </span>
                            {m.year && <ChevronRight />}
                          </button>
                          {m.builtin == null && (
                            <button
                              className="icon"
                              aria-label={ui('Xóa {title}', { title: m.title })}
                              onClick={() => ask(m.id)}
                            >
                              <Trash2 />
                            </button>
                          )}
                        </>
                      )}
                    </div>
                  ))}
                </div>
              </React.Fragment>
            )
          })}
        </>
      )}
      <details className="filmCredits" hidden={source === 'songs'}>
        <summary>{ui("Nguồn và giấy phép phim")}</summary>
        <p>
          {ui("Speakly trích lời thoại gốc, chuyển sang MP3 đơn kênh, cân âm lượng và bổ sung bản dịch cùng mốc từ ước lượng.")}
        </p>
        {builtins.map((m) => (
          <p key={m.id}>
            <a target="_blank" rel="noreferrer" href={m.source}>
              {m.title} ({m.year})
            </a>
            {' · '}
            {m.credit} ·{' '}
            {m.licenseUrl ? (
              <a target="_blank" rel="noreferrer" href={m.licenseUrl}>
                {m.license}
              </a>
            ) : (
              m.license
            )}
            {m.releaseUrl && (
              <>
                {' '}
                ·{' '}
                <a href={m.releaseUrl} rel="noreferrer" target="_blank">
                  {ui("Bản phát hành trên Wikimedia")}
                </a>
              </>
            )}
          </p>
        ))}
      </details>
    </div>
  )
}
