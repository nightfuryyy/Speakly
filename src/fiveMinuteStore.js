const storageKey = 'speakly-five-minute'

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
    localStorage.setItem(storageKey, JSON.stringify(state))
    pending = undefined
    return true
  } catch {
    pending = state
    return false
  }
}

export function hasDueRoutine(today = routineDay()) {
  return Object.values(readRoutine().reviews).some((due) => due <= today)
}
