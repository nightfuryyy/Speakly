import { useUiText } from './UiLanguage.jsx'
import React, { createContext, useContext, useEffect, useMemo, useState } from 'react'
import { Database, BookOpen, RotateCcw } from 'lucide-react'
import { topics } from './lessons'
import songs from './songs.json'
import films from './filmCatalog'
import dialogues from './dialogues.json'
import { watchSources } from './watchSources'
import { interviewTracks } from './interviewBank'
import { passages } from './passages'
import { situations } from './situations'
import { studyLessons } from './studyLessons'
import { selectedSource, rememberSource, requestPage, mergePage, sentenceIndex } from './content'
import './curriculum.css'

const bundled = {
  topic: topics, song: songs, film: films, dialogue: dialogues, watch: watchSources,
  interview: interviewTracks, passage: passages, lesson: studyLessons, situation: situations,
}
const topicsOnly = ['topic']
// Same screen order as main.jsx. Never download an entire growing catalog on boot.
const byScreen = [
  topicsOnly, topicsOnly, topicsOnly, ['film', 'watch'], ['film', 'dialogue'],
  ['interview'], ['topic', 'film', 'song'], topicsOnly,
  ['passage', 'lesson', 'situation'], topicsOnly, ['song'],
]
const labels = {
  topic: 'chủ đề', film: 'phim', dialogue: 'đoạn nghe', watch: 'nguồn xem', song: 'bài hát',
  interview: 'bộ phỏng vấn', passage: 'bài đọc', lesson: 'bài nói', situation: 'tình huống',
}
export const Curriculum = createContext(bundled)
export const useContent = () => useContext(Curriculum)

export function useCurriculum(screen) {
  const [source, setSource] = useState(selectedSource)
  const [pages, setPages] = useState({})
  const [more, setMore] = useState('')
  const remote = source === 'tidb'
  const visible = byScreen[screen]
  const pending = remote && visible.some(k => !pages[k])

  function choose(next) {
    rememberSource(next)
    setMore('')
    setPages({})
    setSource(next)
  }

  useEffect(() => {
    if (!remote) return
    const wanted = more ? [more] : visible.filter(kind => !pages[kind])
    if (!wanted.length) return
    const controller = new AbortController()
    const timeout = setTimeout(() => controller.abort(), 6500)
    let active = true
    async function read(kind) {
      const current = pages[kind]
      try {
        const page = await requestPage(kind, current?.next, controller.signal)
        // Dialogue indexes refer to the original, append-only film slots.
        if (kind === 'dialogue') {
          const valid = page.items.filter(row => films[row?.exercise?.film])
          page.skipped = (page.skipped || 0) + page.items.length - valid.length
          page.items = valid
        }
        return [kind, mergePage(kind, bundled[kind], page, current)]
      } catch (err) {
        return [kind, { ...current, error: err.message === 'not_configured' ? 'config' : 'failed' }]
      }
    }
    Promise.all(wanted.map(read)).then(entries => {
      clearTimeout(timeout)
      if (!active) return
      setPages(prev => ({ ...prev, ...Object.fromEntries(entries) }))
      setMore('')
    })
    return () => {
      active = false
      clearTimeout(timeout)
      controller.abort()
    }
  }, [pages, remote, visible, more])

  const data = useMemo(() => {
    const data = { ...bundled, remote }
    if (remote) for (const [kind, page] of Object.entries(pages)) {
      if (page.content) data[kind] = page.content
    }
    data.sentences = sentenceIndex(data.topic)
    return data
  }, [pages, remote])
  return { remote, choose, visible, pages, data, more, setMore, pending }
}

export function SourcePicker({ catalog, library, onChange, openLibrary }) {
  const ui = useUiText()
  const { remote, visible, pages, pending, more, setMore } = catalog
  if (!library && !remote) return null
  const portable = location.protocol === 'file:' || !!window.speaklyAudio
  const count = visible.reduce((n, kind) => n + (pages[kind]?.loaded?.size || 0), 0)
  const offline = visible.reduce((n, kind) =>
    n + (pages[kind]?.content || bundled[kind]).length - (pages[kind]?.loaded?.size || 0), 0)
  const config = visible.some(kind => pages[kind]?.error === 'config')
  const error = visible.some(kind => pages[kind]?.error || pages[kind]?.skipped)
  const description = !remote
    ? ui(portable ? 'Bản ngoại tuyến chỉ dùng bài có sẵn.' : 'Dùng bài đi kèm ứng dụng. Tiến độ vẫn lưu trên thiết bị.')
    : pending ? ui('Đang tải nội dung từ TiDB…')
    : !count ? ui(config ? 'Máy chủ chưa cấu hình TiDB.' : 'Chưa tải được bài từ TiDB.') + ' ' +
        ui('Đang dùng bài có sẵn.')
    : ui('{count} mục từ TiDB', { count }) + (offline ? ' · ' +
        ui('{count} mục dùng bản có sẵn', { count: offline }) : '') +
      (error ? '. ' + ui('Một số mục chưa tải được.') : '')
  return (
    <section className={library ? 'card contentPicker' : 'contentStatus'} aria-label={ui("Nguồn bài học")}>
      {library && (
        <div>
          <strong>{ui("Nguồn bài học")}</strong>
          <div className="sourceButtons" role="group" aria-label={ui("Chọn nguồn bài học")}>
            <button type="button" aria-pressed={!remote} onClick={() => remote && onChange('offline')}>
              <BookOpen /> {ui("Nội dung có sẵn")}
            </button>
            <button type="button" aria-pressed={remote} disabled={portable}
              onClick={() => !remote && onChange('tidb')}>
              <Database /> {ui("Nội dung từ TiDB")}
            </button>
          </div>
        </div>
      )}
      <div>
        <span role="status">{description}</span>
        {!library && <button className="keyLink" onClick={openLibrary}>{ui("Đổi nguồn")}</button>}
        {remote && library && !pending && (
          <button className="keyLink" onClick={() => onChange('tidb')}>
            <RotateCcw /> {error || !count ? ui("Thử lại") : ui("Tải lại")}
          </button>
        )}
        {remote && visible.filter(kind => pages[kind]?.next).map(kind => (
          <button className="keyLink" disabled={!!more} key={kind} onClick={() => setMore(kind)}>
            {more === kind ? ui("Đang tải…") : ui('Tải thêm {kind}', { kind: ui(labels[kind]) })}
          </button>
        ))}
      </div>
    </section>
  )
}
