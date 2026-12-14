// Shared with the authenticated Worker. This is intentionally NOT a full backup.
// No settings, profiles, entered text, flashcards, recordings or imported files.
import { isValidGroup } from './backup.js'

export const progressLimit = 96 * 1024
export const progressGroups = [
  'speakly-stats', 'speakly-stars', 'speakly-review', 'speakly-rate',
  'speakly-dictation', 'speakly-drills', 'speakly-five-minute',
]
const record = value => value && Object.getPrototypeOf(value) === Object.prototype
// Old lesson IDs could include private titles. Never send those to a server.
const lesson = id => typeof id === 'string' && /^[a-z0-9][a-z0-9_-]{0,119}(?:#[0-9]{1,4})?$/.test(id)
const validGroup = (name, value) => {
  if (!progressGroups.includes(name) || !isValidGroup(name, value)) return false
  if (name === 'speakly-drills') return value.every(lesson)
  if (name !== 'speakly-five-minute') return true
  return (!value.active || lesson(value.active.id)) &&
    (value.paused || []).every(entry => lesson(entry.id)) &&
    Object.keys(value.reviews).every(lesson) && Object.keys(value.intervals || {}).every(lesson)
}
export function validProgress(data) {
  return record(data) && Object.keys(data).length > 0 &&
    Object.entries(data).every(([name, value]) => validGroup(name, value)) &&
    new TextEncoder().encode(JSON.stringify(data)).length <= progressLimit
}
export const validRevision = id =>
  typeof id === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(id)
export const validScope = id => typeof id === 'string' && /^[0-9a-f]{64}$/.test(id)
export function localProgress() {
  const data = {}
  for (const key of progressGroups) {
    const raw = localStorage.getItem(key)
    if (raw !== null) data[key] = JSON.parse(raw)
  }
  if (!Object.keys(data).length) return null
  if (!validProgress(data)) throw Error('invalid_progress')
  return data
}

export function saveProgressGroup(key, value) {
  localStorage.setItem(key, JSON.stringify(value))
  if (typeof window !== 'undefined') window.dispatchEvent(new Event('speakly-progress'))
}
