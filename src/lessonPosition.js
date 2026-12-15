import { useLayoutEffect, useRef } from 'react'
import { builtinId } from './builtinIds.js'
import { validId } from './contentContract.js'

const paths = { topic: '', film: '#phim', passage: '#luyen-doc', lesson: '#tai-lieu' }
const identity = (kind, item, slot) => item.progressId || item.catalogId || builtinId(kind, item, slot)

// History is authoritative per entry. A preview host may clear history.state
// on refresh, and opening a fresh tab also lacks that state. Keep a small
// fallback for public speaking topics only, never draft or imported content.
const topicKey = 'speakly-lesson-position'

function storedTopic() {
  try {
    const position = JSON.parse(localStorage.getItem(topicKey))
    if (validId('topic', position?.id) && Number.isInteger(position.line) &&
      position.line >= 0 && position.line < 10000)
      return { hash: '', id: position.id, line: position.line }
  } catch { /* Storage can be disabled. */ }
  return null
}

export function readTopicPosition(topics) {
  const position = storedTopic()
  if (!position) return null
  const slot = topics.findIndex((item, i) => identity('topic', item, i) === position.id)
  return topics[slot]?.lines[position.line] ? { slot, line: position.line } : null
}

// Keep each browser history entry independent. Never serialize a lesson object,
// imported media, private text, audio, conversations or provider settings.
export function useLessonPosition(kind, items, slot, line, pending, restore) {
  const initial = useRef(true)
  const waiting = useRef(null)
  const written = useRef(null)
  useLayoutEffect(() => {
    if (!kind || paths[kind] !== location.hash) {
      initial.current = false
      waiting.current = null
      return
    }
    if (waiting.current && (waiting.current.kind !== kind || waiting.current.slot !== slot || waiting.current.line !== line)) {
      initial.current = false
      waiting.current = null
    }
    let saved
    try {
      saved = history.state?.speaklyPosition
    } catch { /* The host may forbid access to history. */ }
    const entry = saved?.hash === location.hash && validId(kind, saved.id) &&
      Number.isInteger(saved.line) && saved.line >= -1 && saved.line < 10000
    if (initial.current && !entry && kind === 'topic') saved = storedTopic()
    if (initial.current && (entry || (kind === 'topic' && saved))) {
      const target = items.findIndex((item, i) => identity(kind, item, i) === saved.id)
      // Avoid erasing a remote-only selection while the first page is loading.
      if (target < 0) {
        waiting.current = { kind, slot, line }
        initial.current = pending
        return
      }
      waiting.current = null
      const item = items[target]
      const found = kind === 'film' ? item.cues[saved.line]
          : kind === 'lesson' ? [0, 1].includes(saved.line)
          : item.lines[saved.line] || (kind === 'passage' && saved.line === -1)
      if (found && (target !== slot || saved.line !== line)) {
        // A replayed mount effect still sees the default slot. Keep reading
        // until the restored render commits, rather than writing that default.
        restore(target, saved.line)
        return
      }
    }
    initial.current = false
    // Keep a missing remote ID through outages but do not jump mid-exercise
    // when a later page arrives. An explicit selection takes precedence.
    if (waiting.current) return
    const id = items[slot] && identity(kind, items[slot], slot)
    // An imported file or draft invalidates the previous position, but isn't saved itself.
    const position = validId(kind, id) ? { hash: location.hash, id, line } : null
    if (kind === 'topic' && position && items[slot].lines[line] &&
      (written.current?.id !== id || written.current?.line !== line)) {
      try {
        localStorage.setItem(topicKey, JSON.stringify({ id, line }))
        written.current = position
      } catch { /* Per-entry history still works without localStorage. */ }
    }
    if ((entry && saved.id === id && saved.line === line) || (!position && !saved)) return
    try {
      history.replaceState({ ...history.state, speaklyPosition: position }, '')
    } catch { /* The host may forbid changes to history. */ }
  }, [kind, items, slot, line, pending, restore])
}
