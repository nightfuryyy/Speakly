import React, { useState } from 'react'
import { CopyPlus, Check } from 'lucide-react'
import { saveFlashcard } from './Flashcards'
export function CardButton({ front, back, example, source }) {
  const [message, notify] = useState('')
  const [writing, edit] = useState(false)
  const [meaning, set] = useState('')
  function add() {
    if (!back && !meaning.trim()) {
      edit(true)
      return
    }
    const created = saveFlashcard({
      front,
      back: back || meaning.trim(),
      example: example || '',
      source,
    })
    notify(created ? 'Đã thêm vào Thẻ của tôi' : 'Thẻ đã có trong bộ')
    edit(false)
  }
  if (writing)
    return (
      <div className="quickCard">
        <b lang="en">{front}</b>
        <input
          autoFocus
          aria-label="Nghĩa tiếng Việt"
          maxLength={360}
          placeholder="Nhập nghĩa tiếng Việt…"
          value={meaning}
          onChange={(e) => set(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter') add()
          }}
        />
        <button onClick={() => edit(false)}>Hủy</button>
        <button disabled={!meaning.trim()} onClick={add}>
          Lưu thẻ
        </button>
      </div>
    )
  return (
    <button className="addToCards" onClick={add}>
      {message ? (
        <>
          <Check size={15} />
          {message}
        </>
      ) : (
        <>
          <CopyPlus size={15} />
          Tạo flashcard
        </>
      )}
    </button>
  )
}

export function MissedCards({ edits, lines, source }) {
  const missed = [
    ...new Set(edits.filter((e) => e.type !== 'correct' && e.expected).map((e) => e.expected)),
  ]
  const [choice, pick] = useState('')
  if (!missed.length) return null
  const front = missed.includes(choice) ? choice : missed[0]
  const escaped = front.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
  const example =
    lines.find((line) => new RegExp('(?:^|[^a-z])' + escaped + '(?:[^a-z]|$)', 'i').test(line)) ||
    lines[0]
  return (
    <details className="missedCards">
      <summary>Lưu từ cần luyện vào flashcard</summary>
      <label>
        Từ trong bài{' '}
        <select aria-label="Từ trong bài" value={front} onChange={(e) => pick(e.target.value)}>
          {missed.map((word) => (
            <option key={word}>{word}</option>
          ))}
        </select>
      </label>
      <CardButton key={front} front={front} example={example} source={source} />
    </details>
  )
}
