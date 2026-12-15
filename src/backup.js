import { topics } from './lessons.js'
import { interviewLevels, interviewTracks } from './interviewBank.js'

const format = 'speakly-backup-1'
const profileKey = 'speakly-interview-profile'
const record = (value) =>
  value !== null && typeof value === 'object' && Object.getPrototypeOf(value) === Object.prototype
const text = (value) => typeof value === 'string'
const nonempty = (value) => text(value) && value.trim() !== ''
const id = (value) => nonempty(value) && !['__proto__', 'prototype', 'constructor'].includes(value)
const sentences = new Set(topics.flatMap((topic, i) => topic.lines.map((_, j) => i + '-' + j)))
// Remote-only topic keys stay valid when the catalog is offline. Never
// reinterpret an unknown key as a local slot or grant arbitrary object keys.
export const sentence = value => sentences.has(value) ||
  (text(value) && /^topic:[a-z0-9][a-z0-9_-]{0,119}:(?:0|[1-9]\d?)$/.test(value))
const day = (value) => text(value) && /^\d{4}-\d{2}-\d{2}$/.test(value)
const bool = (value) => typeof value === 'boolean'
const integer = (min, max) => (value) => Number.isSafeInteger(value) && value >= min && value <= max
const optional = (check) => (value) => value === undefined || check(value)
const oneOf =
  (...choices) =>
  (value) =>
    choices.includes(value)
const list = (check) => (value) => Array.isArray(value) && value.every(check)
const map = (key, item) => (value) =>
  record(value) && Object.entries(value).every(([name, entry]) => key(name) && item(entry))
const fields = (schema) => (value) =>
  record(value) &&
  Object.keys(value).every((key) => Object.hasOwn(schema, key)) &&
  Object.entries(schema).every(([key, check]) => check(value[key]))

const scheduleItem = (maxDays) =>
  fields({
    days: integer(0, maxDays),
    dueAt: (value) => Number.isFinite(value) && value >= 0 && value < 8.64e15,
  })

const routineStep = (max) =>
  fields({
    id,
    step: integer(0, max),
    hints: optional(integer(0, 3)),
    heard: optional(bool),
    revealedFor: optional(day),
  })

// Retain records from versions that stored only part of the profile or filter settings.
const profile = fields({
  trackId: optional(value => interviewTracks.some(t => t.id === value) ||
    (id(value) && /^[a-z0-9][a-z0-9_-]{0,119}$/.test(value))),
  level: optional(oneOf(...interviewLevels)),
  currentJob: optional((value) => text(value) && value.length <= 240),
  title: optional((value) => text(value) && value.length <= 90),
  preferences: optional((value) => text(value) && value.length <= 800),
  job: optional((value) => text(value) && value.length <= 1600),
  size: optional(oneOf(3, 6)),
  remember: optional(oneOf(true)),
})

const validators = {
  'speakly-stats': fields({
    days: map((value) => /^\d{4}-\d{1,2}-\d{1,2}$/.test(value), integer(0, Number.MAX_SAFE_INTEGER)),
    done: list(sentence),
  }),
  'speakly-stars': list(sentence),
  'speakly-rate': oneOf(0.5, 0.75, 1, 1.25),
  'speakly-dictation': list(fields({ score: integer(0, 100), dialogue: bool })),
  'speakly-dictation-mistakes': list(
    fields({ key: id, wordIndexes: list(integer(0, Number.MAX_SAFE_INTEGER)) }),
  ),
  'speakly-review': map(sentence, scheduleItem(180)),
  'speakly-five-minute': fields({
    active: optional((value) => value === null || routineStep(4)(value)),
    paused: optional(list(routineStep(3))),
    reviews: map(id, day),
    intervals: optional(map(id, integer(1, 30))),
  }),
  'speakly-drills': list(id),
  'speakly-library-filters': fields({
    category: optional(text),
    type: optional(oneOf('', 'audio', 'text')),
    level: optional(oneOf('', 'A1', 'A2', 'B1', 'B2')),
    query: optional(text),
    unfinished: optional(bool),
  }),
  'speakly-flashcards': fields({
    cards: list(
      fields({ id, front: nonempty, back: nonempty, example: optional(text), source: optional(text) }),
    ),
    schedule: map(id, scheduleItem(120)),
  }),
  [profileKey]: profile,
}

export const backupKeys = Object.keys(validators)

export function isValidGroup(key, value) {
  return Object.hasOwn(validators, key) && validators[key](value)
}

export function exportBackup({ includeProfile = false } = {}) {
  const data = {}
  const skipped = []
  for (const key of backupKeys) {
    if (key === profileKey && !includeProfile) continue
    try {
      const raw = localStorage.getItem(key)
      if (raw === null) continue
      const value = JSON.parse(raw)
      if (!isValidGroup(key, value)) {
        skipped.push(key)
        continue
      }
      data[key] = value
    } catch {
      skipped.push(key)
    }
  }
  return { format, exportedAt: new Date().toISOString(), data, skipped }
}

export function downloadBackup(options) {
  const { skipped, ...backup } = exportBackup(options)
  const count = Object.keys(backup.data).length
  if (count) {
    const link = document.createElement('a')
    link.download = 'speakly-backup-' + backup.exportedAt.slice(0, 10) + '.json'
    link.href = URL.createObjectURL(new Blob([JSON.stringify(backup, null, 1)], { type: 'application/json' }))
    link.click()
    setTimeout(() => URL.revokeObjectURL(link.href), 3000)
  }
  return { count, skipped }
}

export function readBackup(text, { includeProfile = false } = {}) {
  const doc = JSON.parse(text)
  if (doc?.format !== format || !record(doc.data)) throw Error('Tệp này không phải bản sao lưu Speakly.')

  const entries = Object.entries(doc.data).filter(
    ([key]) => Object.hasOwn(validators, key) && (key !== profileKey || includeProfile),
  )
  if (!entries.length) {
    if (Object.hasOwn(doc.data, profileKey))
      throw Error('Bản sao lưu chỉ có hồ sơ phỏng vấn. Chọn khôi phục hồ sơ để tiếp tục.')
    throw Error('Bản sao lưu không có dữ liệu học.')
  }
  for (const [key, value] of entries) {
    if (!isValidGroup(key, value)) throw Error('Dữ liệu không hợp lệ trong nhóm ' + key + '.')
  }
  return entries.map(([key, value]) => [key, key === profileKey ? { ...value, remember: true } : value])
}

export function restoreBackup(entries, { includeProfile = false } = {}) {
  // Prepare and snapshot every value before attempting the first write.
  const seen = new Set()
  const changes = entries.map(([key, value]) => {
    if (
      seen.has(key) ||
      !isValidGroup(key, value) ||
      (key === profileKey && (!includeProfile || value.remember !== true))
    )
      throw Error('Dữ liệu không hợp lệ trong nhóm ' + key + '.')
    seen.add(key)
    return { key, next: JSON.stringify(value), before: localStorage.getItem(key) }
  })
  const written = []
  try {
    for (const change of changes) {
      if (change.before === change.next) continue
      localStorage.setItem(change.key, change.next)
      written.push(change)
    }
  } catch (cause) {
    // Release any extra space used by successful writes before recovering larger originals.
    let recovered = true
    for (const { key } of written) {
      try {
        localStorage.removeItem(key)
      } catch {
        recovered = false
      }
    }
    for (const { key, before } of written) {
      if (before === null) continue
      try {
        localStorage.setItem(key, before)
      } catch {
        recovered = false
      }
    }
    throw Error(
      recovered
        ? 'Không thể khôi phục bản sao lưu. Dữ liệu cũ đã được giữ lại.'
        : 'Trình duyệt không thể hoàn tác toàn bộ thay đổi. Hãy giữ tệp sao lưu.',
      { cause },
    )
  }
}
