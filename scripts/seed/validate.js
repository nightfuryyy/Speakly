import { practiceKinds, toPractice } from '../../src/practiceCatalog.js'
import { lstatSync, realpathSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { resolve, sep } from 'node:path'

const publicRoot = fileURLToPath(new URL('../../public/', import.meta.url))
const builtins = new Set([
  'film',
  'song',
  'topic',
  'passage',
  'dialogue',
  'watch',
  'interview',
  'lesson',
  'situation',
  ...practiceKinds,
])
const hosts = new Set([
  'archive.org',
  'creativecommons.org',
  'durian.blender.org',
  'mango.blender.org',
  'studio.blender.org',
  'commons.wikimedia.org',
  'learnenglish.britishcouncil.org',
  'learnenglishteens.britishcouncil.org',
  'learnenglishkids.britishcouncil.org',
  'www.newyorker.com',
])
const text = (value, max = 65535) =>
  typeof value === 'string' && value.trim() && Buffer.byteLength(value) <= max
const uint = (n) => Number.isInteger(n) && n >= 0 && n <= 4294967295
const optional = (v, check) => v === null || check(v)
const metadata = (m) => m && typeof m === 'object' && !Array.isArray(m) && text(JSON.stringify(m), 65536)
const requireValid = (valid, part) => {
  if (!valid) throw new Error('Invalid built-in ' + part + '.')
}

function publicLink(source) {
  const url = new URL(source)
  return (
    url.protocol === 'https:' &&
    hosts.has(url.hostname) &&
    !url.username &&
    !url.password &&
    !url.port &&
    !url.search
  )
}

function localFile(path) {
  const file = resolve(publicRoot, '.' + path)
  const stat = lstatSync(file)
  return (
    stat.isFile() &&
    stat.size > 0 &&
    realpathSync(file) === file &&
    file.startsWith(resolve(publicRoot) + sep)
  )
}

// TiDB installations may not enforce CHECK. Validate locally before opening a
// connection. This is an importer for the public built-ins, not arbitrary JSON.
export function validateManifest(manifest) {
  const items = new Map()
  const practice = new Map()
  const assets = new Set()
  const positions = new Map()
  const next = (key, n) => {
    requireValid(uint(n) && n === (positions.get(key) ?? 0), 'order')
    positions.set(key, n + 1)
  }
  for (const row of manifest.content_items) {
    const { id, kind, slug, level, title_en, title_vi, sort_order, metadata: m } = row
    requireValid(
      builtins.has(kind) &&
        text(slug, 120) &&
        /^[a-z0-9-]+$/.test(slug) &&
        text(id, 160) &&
        id === kind + ':' + slug &&
        !items.has(id),
      'id',
    )
    requireValid(
      (title_en || title_vi) &&
        [title_en, title_vi].every((t) => optional(t, (v) => text(v, 255))) &&
        optional(level, (v) => text(v, 16)) &&
        row.status === 'published' &&
        uint(row.version) &&
        row.version > 0,
      'header',
    )
    requireValid(
      metadata(m) && m.origin === 'speakly-builtin' && m.legacyIndex === sort_order,
      'metadata',
    )
    next(kind, sort_order)
    items.set(id, row)
    if (practiceKinds.includes(kind)) practice.set(id, { ...row, segments: [], exercises: [], media: [] })
    if (kind === 'film') {
      requireValid(
        text(m.credit) &&
          text(m.license) &&
          publicLink(m.licenseUrl) &&
          publicLink(m.source) &&
          (!m.releaseUrl || publicLink(m.releaseUrl)),
        'film credits',
      )
    }
    if (kind === 'song') {
      const a = m.audio
      requireValid(
        a
          ? text(a.credit) && publicLink(a.source) && publicLink(a.licenseUrl)
          : uint(m.bpm) && m.bpm > 0 && m.melody?.length,
        'song credits or melody',
      )
    }
    if (kind === 'watch') requireValid(publicLink(m.url), 'watch link')
  }
  requireValid(
    Array.from(builtins).every((k) => positions.get(k)),
    'catalog',
  )
  for (const { kind, parent_id, metadata: m } of items.values()) {
    const parent = items.get(parent_id)
    const valid =
      kind === 'dialogue'
        ? parent?.kind === 'film' && parent.metadata.legacyIndex === m.film
        : kind === 'situation'
          ? parent?.kind === 'topic'
          : parent_id === null
    requireValid(valid, 'parent')
  }
  for (const s of manifest.content_segments) {
    practice.get(s.content_id)?.segments.push(s)
    const parent = items.get(s.content_id)
    requireValid(
      parent &&
        text(s.text_en) &&
        [s.text_vi, s.ipa, s.tip_vi].every((v) => optional(v, text)) &&
        optional(s.speaker, (v) => text(v, 120)) &&
        metadata(s.metadata),
      'segment',
    )
    requireValid(
      optional(s.start_ms, uint) &&
        (s.end_ms === null || (uint(s.start_ms) && uint(s.end_ms) && s.end_ms > s.start_ms)),
      'timing',
    )
    if (['film', 'topic', 'song'].includes(parent.kind)) requireValid(text(s.text_vi), 'translation')
    if (parent.kind === 'film') {
      const { words, origin, phrase } = s.metadata
      requireValid(
        uint(s.start_ms) &&
          uint(s.end_ms) &&
          Number.isFinite(origin) &&
          origin >= 0 &&
          origin * 1000 <= s.start_ms &&
          words?.length &&
          words.every((w) => text(w.word) && w.start >= 0 && w.end >= w.start) &&
          phrase?.length === 2 &&
          phrase.every((n) => uint(n) && n < words.length),
        'film cue',
      )
    }
    next('segment:' + s.content_id, s.position)
  }
  for (const q of manifest.content_exercises) {
    requireValid(
      items.has(q.content_id) &&
        text(q.kind, 32) &&
        text(q.prompt_en) &&
        optional(q.prompt_vi, text) &&
        metadata(q.metadata),
      'exercise',
    )
    practice.get(q.content_id)?.exercises.push(q)
    const { hint, lineIndex, choices, answer } = q.metadata
    if (['roleplay', 'flashcard', 'cloze'].includes(q.kind)) {
      const index = q.kind === 'roleplay' ? hint : lineIndex
      requireValid(uint(index) && index < positions.get('segment:' + q.content_id), 'line reference')
    }
    if (q.kind === 'cloze') requireValid(choices?.includes(answer), 'cloze')
    next('exercise:' + q.content_id, q.position)
  }
  for (const a of manifest.media_assets) {
    requireValid(
      text(a.id, 160) &&
        !assets.has(a.id) &&
        a.kind === 'audio' &&
        a.mime_type === 'audio/mpeg' &&
        optional(a.duration_ms, uint) &&
        metadata(a.metadata) &&
        a.metadata.origin === 'speakly-builtin',
      'asset',
    )
    requireValid(
      text(a.url, 2048) &&
        /^\/audio\/(?:[a-z]+\/)?[a-z0-9-]+\.mp3$/.test(a.url) &&
        localFile(a.url) &&
        ['/licenses.txt', '/film-credits.txt', '/audio/songs/CREDITS.txt'].includes(
          a.metadata.credits,
        ) &&
        localFile(a.metadata.credits),
      'public audio',
    )
    assets.add(a.id)
  }
  for (const { content_id, role, position, asset_id } of manifest.content_media) {
    requireValid(items.has(content_id) && assets.has(asset_id) && text(role, 32), 'audio link')
    next('link:' + content_id + ':' + role, position)
    requireValid(!practice.has(content_id), 'unexpected practice audio')
  }
  for (const row of practice.values()) {
    try {
      toPractice(row)
    } catch {
      throw Error('Invalid built-in ' + row.kind + ' practice.')
    }
  }
}
