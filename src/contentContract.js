// Shared by the Worker and the browser. Only these public exercise types can be
// rendered. No arbitrary media fetches, HTML, SQL or object-store credentials.
import { practiceKinds, validPractice } from './practiceCatalog.js'

export const kinds = ['topic', 'film', 'dialogue', 'song', 'lesson', 'situation', 'passage', 'interview', 'watch', ...practiceKinds]

export function validId(kind, id) {
  return typeof id === 'string' && id.startsWith(kind + ':') &&
    /^[a-z0-9][a-z0-9_-]{0,119}$/.test(id.slice(kind.length + 1))
}

const text = value => typeof value === 'string' && value.trim().length > 0 && value.length <= 4096
const fields = (...values) => values.every(text)
const list = (values, check, max = 96) =>
  Array.isArray(values) && values.length > 0 && values.length <= max && values.every(check)
const media = path => text(path) && /^\/audio\/(?:[a-zA-Z0-9_-]+\/)*[a-zA-Z0-9_-]+\.mp3$/.test(path)
const link = url => text(url) && /^https:\/\/(?:[a-z0-9-]+\.)*(?:archive\.org|blender\.org|creativecommons\.org|wikimedia\.org|britishcouncil\.org|newyorker\.com)\//i.test(url)
const time = value => Number.isFinite(value) && value >= 0
const pair = o => fields(o.en, o.vi)

function validSong(s) {
  if (!fields(s.level, s.topic, s.promptVI) || !list(s.lines, pair) || !list(s.phrases, pair) ||
      !list(s.cloze, q => Number.isInteger(q.lineIndex) && text(q.answer) &&
        s.lines[q.lineIndex]?.en.includes(q.answer) && list(q.choices, text, 8) &&
        q.choices.includes(q.answer))) return false
  const a = s.audio
  if (a) return text(a.file) && /^[a-zA-Z0-9_-]+\.mp3$/.test(a.file) && text(a.credit) &&
    link(a.source) && link(a.licenseUrl) && a.starts.length === s.lines.length &&
    list(a.starts, (v, i) => time(v) && (i === 0 ? v === 0 : v > a.starts[i - 1]))
  // Bound synthesized sample counts even if a score has been edited incorrectly.
  return Number.isInteger(s.bpm) && s.bpm >= 50 && s.bpm <= 240 &&
    list(s.melody, notes => list(notes, n => Number.isInteger(n) && n >= 0 && n <= 127, 32)) &&
    s.melody.length === s.lines.length && s.melody.flat().length <= 200
}

function validCue(c) {
  return fields(c.text, c.vi) && media(c.url) && time(c.start) && time(c.end) && c.end > c.start &&
    time(c.origin) && list(c.words, w => text(w.word) && time(w.start) && time(w.end)) &&
    Array.isArray(c.phrase) && c.phrase.length === 2 && c.phrase.every(n => Number.isInteger(n) && c.words[n]) &&
    c.phrase[0] <= c.phrase[1]
}

export function validExercise(kind, item) {
  if (practiceKinds.includes(kind)) return validPractice(kind, item)
  if (!item || !text(kind === 'topic' ? item.name : kind === 'dialogue' ? item.url : item.title)) return false
  switch (kind) {
    case 'topic':
      return fields(item.level, item.role) && list(item.lines, line => Array.isArray(line) &&
        line.length === 4 && line.every(text)) && list(item.questions, q => pair(q) &&
        Number.isInteger(q.hint) && item.lines[q.hint], item.lines.length)
    case 'film':
      return Number.isInteger(item.year) && fields(item.credit, item.license, item.sourceLabel) &&
        link(item.source) && link(item.licenseUrl) && (!item.releaseUrl || link(item.releaseUrl)) &&
        list(item.cues, validCue)
    case 'dialogue':
      return (item.filmId != null ? validId('film', item.filmId)
        : Number.isInteger(item.film) && item.film >= 0) && time(item.start) &&
        media(item.url) && list(item.lines, text, 12)
    case 'song':
      return validSong(item)
    case 'passage':
      return fields(item.level, item.tip) && list(item.lines, text)
    case 'lesson':
      return fields(item.question, item.text, item.tip, item.phrase, item.meaning) &&
        (item.level == null || text(item.level)) && (item.category == null || text(item.category))
    case 'situation':
      return fields(item.level, item.role, item.phrase, item.category, item.text, item.line,
        item.question, item.tip, item.goal, item.starter, item.answer, item.recall)
    case 'interview':
      return list(item.questions, q => pair(q) && fields(q.tip, q.example)) && item.questions.length >= 6
    case 'watch':
      return ['film', 'lesson'].includes(item.kind) && link(item.url) &&
        fields(item.level, item.source, item.access, item.situation, item.task)
    default:
      return false
  }
}
