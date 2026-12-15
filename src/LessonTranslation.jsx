import React, { useState } from 'react'
import { useUiLanguage, useUiText } from './UiLanguage.jsx'

export function LessonTranslation({ value }) {
  const language = useUiLanguage()
  const ui = useUiText()
  const [expanded, setExpanded] = useState(false)
  if (!value) return null
  const text = <p className="translation" lang="vi">{value}</p>
  if (language === 'vi') return text
  return (
    <div>
      <button type="button" className="keyLink" aria-expanded={expanded} onClick={() => setExpanded(!expanded)}>
        {ui(expanded ? 'Ẩn bản dịch' : 'Xem bản dịch')}
      </button>
      {expanded && text}
    </div>
  )
}
