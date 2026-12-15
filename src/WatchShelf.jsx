import { useUiText } from './UiLanguage.jsx'
import { Select } from './Select.jsx'
import React, { useState } from 'react'
import { ExternalLink } from 'lucide-react'
import { useContent } from './Curriculum'

export function WatchShelf() {
  const ui = useUiText()
  const { watch: watchSources } = useContent()
  const [kind, select] = useState('all')
  const filtered = kind === 'all'
    ? watchSources
    : watchSources.filter((source) => source.kind === kind || source.level === kind || (kind === 'B1–B2' && ['B1','B2'].includes(source.level)))
  const hasFilms = watchSources.some((source) => source.kind === 'film')
  return (
    <details className="card watchShelf">
      <summary><strong>{ui("Nguồn xem thêm")}</strong><span>{watchSources.length} nguồn · xem ngoài Speakly</span></summary>
      <div className="watchShelfBody">
        <p>Nghe một đoạn ngắn, ghi lại một cụm hữu ích, rồi trả lời câu luyện bên dưới bằng lời của bạn.</p>
        <label>
          <span>{ui("Lọc nguồn xem")}</span>
          <Select value={kind} onChange={(event) => select(event.target.value)}>
            <option value="all">{ui("Tất cả nguồn")}</option>
            {hasFilms && <option value="film">{ui("Phim, phim ngắn và trailer")}</option>}
            <option value="lesson">{ui("Video học tiếng Anh")}</option>
            <option value="A1–A2">Video A1–A2</option>
            <option value="A2–B1">{ui("Truyện phim A2–B1")}</option>
            <option value="B1–B2">Video B1–B2</option>
          </Select>
        </label>
        <ul className="watchSources">
          {filtered.map(({ url, title, source, situation, access, task, level }) => (
            <li key={url}>
              <p className="watchSourceMeta">{level} · {source}</p>
              <h3 lang="en">{title}</h3>
              <p>{situation}</p>
              <p className="watchSourceTask" lang="en">{task}</p>
              <p className="watchSourceMeta">{access}</p>
              <a href={url} target="_blank" rel="noopener noreferrer">
                {ui("Mở")} <span lang="en">{title}</span> {ui("trên trang gốc")} <ExternalLink size={15} aria-hidden="true" />
              </a>
            </li>
          ))}
        </ul>
      </div>
    </details>
  )
}
