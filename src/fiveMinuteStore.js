import { saveProgressGroup } from './progress.js'
import { splitReadingText } from './passages.js'
import { situations } from './situations.js'

const storageKey = 'speakly-five-minute'

export function routinePrompts(items, scenes = situations) {
  return items.flatMap((lesson, order) => {
    const lines = splitReadingText(lesson.text)
    const focus = Math.max(0, lines.findIndex(line =>
      line.toLowerCase().includes(lesson.phrase.toLowerCase()),
    ))
    return lines.map((line, i) => ({
      ...lesson,
      id: lesson.id + '#' + i,
      legacyId: lesson.legacyId && lesson.legacyId + '#' + i,
      line,
      order: order + items.length * ((i - focus + lines.length) % lines.length),
    }))
  }).sort((a, b) => a.order - b.order).concat(scenes)
}

export function routineDay(date = new Date()) {
  return [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, '0'),
    String(date.getDate()).padStart(2, '0'),
  ].join('-')
}

export function routineTomorrow(days=1) {
  const date = new Date()
  date.setDate(date.getDate() + days)
  return routineDay(date)
}

let pending

export function readRoutine() {
  try {
    const saved = pending ?? JSON.parse(localStorage.getItem(storageKey))
    const { active, reviews } = saved ?? {}
    return {
      active:
        typeof active?.id === 'string' && Number.isInteger(active.step) &&
        active.step >= 0 && active.step <= 4
          ? active
          : null,
      ...(Array.isArray(saved?.paused) && { paused: saved.paused.filter(entry =>
        typeof entry?.id === 'string' && Number.isInteger(entry.step) && entry.step >= 0 && entry.step < 4
      ) }),
      intervals: Object.fromEntries(Object.entries(saved?.intervals||{}).filter(([,days])=>Number.isInteger(days)&&days>=1&&days<=30)),
      reviews: Object.fromEntries(
        Object.entries(reviews ?? {}).filter(
          ([, date]) => typeof date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(date),
        ),
      ),
    }
  } catch {
    return { active: null, reviews: {}, intervals:{} }
  }
}

export function writeRoutine(state) {
  try {
    saveProgressGroup(storageKey, state)
    pending = undefined
    return true
  } catch {
    pending = state
    return false
  }
}

export function migrateRoutine(state, prompts) {
  const ids = new Map(prompts.filter(({ legacyId }) => legacyId).map(({ legacyId, id }) => [legacyId, id]))
  // A lesson-level position (e.g. work0) predates sentence IDs. Prompts
  // are ordered with the lesson’s focus sentence first, not always #0.
  for (const { id } of prompts) {
    const lesson = /^(work\d+)#\d+$/.exec(id)?.[1]
    if (lesson && !ids.has(lesson)) ids.set(lesson, id)
  }
  const migrateEntry = (entry) => ids.has(entry?.id) ? { ...entry, id: ids.get(entry.id) } : entry
  function migrateDates(values) {
    let next = values
    for (const [legacyId, id] of ids) {
      if (!Object.hasOwn(values, legacyId)) continue
      if (next === values) next = { ...values }
      if (!Object.hasOwn(next, id)) next[id] = values[legacyId]
      delete next[legacyId]
    }
    return next
  }
  const active = migrateEntry(state.active)
  const reviews = migrateDates(state.reviews)
  const intervals = migrateDates(state.intervals)
  const paused = state.paused?.map(migrateEntry)
  const pausedChanged = paused?.some((entry, i) => entry !== state.paused[i])
  if (active === state.active && reviews === state.reviews && intervals === state.intervals && !pausedChanged)
    return state
  return {
    ...state,
    active,
    reviews,
    intervals,
    ...(paused && {
      paused: paused.filter((entry, i) =>
        entry.id !== active?.id &&
        (entry === state.paused[i] || !state.paused.some((saved) => saved.id === entry.id)),
      ),
    }),
  }
}

export function hasDueRoutine(knownIds, today = routineDay()) {
  const { reviews } = readRoutine()
  return [...knownIds].some((id) => reviews[id] && reviews[id] <= today)
}
