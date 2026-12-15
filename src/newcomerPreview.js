// Synthetic learner data for local QA only. Do not add user data here.
export function newcomerFixtures(mode, now = new Date()) {
  const today = new Date(now)
  const yesterday = new Date(now)
  yesterday.setDate(yesterday.getDate() - 1)
  const day = date => [date.getFullYear(), date.getMonth() + 1, date.getDate()]
    .map((part, i) => String(part).padStart(i ? 2 : 4, '0')).join('-')
  const statsDay = date => [date.getFullYear(), date.getMonth() + 1, date.getDate()].join('-')
  const returning = mode === 'returning'
  return {
    'speakly-stats': returning ? { days: { [statsDay(today)]: 2, [statsDay(yesterday)]: 3 }, done: ['0-0', '0-1', '2-0'] } : null,
    'speakly-stars': returning ? ['0-1', '2-0'] : null,
    'speakly-five-minute': returning ? { active: { id: 'scene-appointment', step: 2, hints: 0 }, intervals: {}, reviews: { 'scene-bus': day(today) } } : null,
    'speakly-flashcards': null,
    'speakly-review': null,
    'speakly-dictation': null,
    'speakly-ui-hints': null,
    'speakly-lesson-position': null,
    'speakly-dictation-mistakes': null,
  }
}

export function applyNewcomerPreview(storage, search) {
  const key = 'speakly-dev-newcomer-backup'
  const selected = new URLSearchParams(search).get('preview')
  const mode = ['new', 'returning'].includes(selected) ? selected : null
  const values = newcomerFixtures(mode)
  const keys = Object.keys(values)
  const prior = JSON.parse(storage.getItem(key) || 'null')
  const change = (name, raw) => raw === null ? storage.removeItem(name) : storage.setItem(name, raw)
  if (!mode) {
    if (prior?.saved) {
      for (const name of keys) if (Object.hasOwn(prior.saved, name)) change(name, prior.saved[name])
      storage.removeItem(key)
    }
    return
  }
  // Leave practice state alone on a normal refresh of the same preview.
  if (prior?.mode === mode) return
  const saved = prior?.saved || Object.fromEntries(keys.map(name => [name, storage.getItem(name)]))
  // Save the original state first so exiting can always undo the fixture.
  storage.setItem(key, JSON.stringify({ mode, saved }))
  for (const name of keys) change(name, values[name] === null ? null : JSON.stringify(values[name]))
}
