// Public, read-only curriculum API. No SQL, credentials, uploaded content or user
// progress cross this boundary. Only a server-side, SELECT-only binding is used.
import { connect } from '@tidbcloud/serverless'
import { toExercise } from '../src/contentAdapter.js'
import { validExercise, validId, kinds } from '../src/contentContract.js'

const pageSize = 24
const maxResponse = 384 * 1024
const maxUpstream = 1024 * 1024
const ttl = 90_000
const cache = new Map()
const headers = {
  'Content-Type': 'application/json; charset=utf-8',
  'X-Content-Type-Options': 'nosniff',
  'Cross-Origin-Resource-Policy': 'same-origin',
  'Cache-Control': 'no-store',
}

function cursor(kind, after) {
  if (!kinds.includes(kind)) throw Error('Invalid kind')
  if (!after) return []
  const split = after.indexOf(':')
  const order = after.slice(0, split)
  const id = after.slice(split + 1)
  if (!/^(0|[1-9]\d{0,9})$/.test(order) || +order > 4294967295 || !validId(kind, id))
    throw Error('Invalid cursor')
  return [+order, +order, id]
}

function metadata(row) {
  const data = typeof row.metadata === 'string' ? JSON.parse(row.metadata) : row.metadata
  return { ...row, metadata: data ?? {} }
}

// One indexed page, then at most three bounded batch reads, never a join that
// multiplies segments by exercises by media. Only validated IDs become params.
// The HTTP driver uses client-side parameter binding (not server PREPARE).
export async function readContentPage(execute, kind, after = '') {
  const args = cursor(kind, after)
  const rows = await execute(
    `SELECT id, kind, slug, parent_id, title_en, title_vi, level, sort_order, version, metadata
       FROM content_items WHERE kind = ? AND status = 'published'
       ${args.length ? 'AND (sort_order > ? OR (sort_order = ? AND id > ?))' : ''}
       ORDER BY sort_order, id LIMIT ${pageSize + 1}`,
    [kind, ...args],
  )
  if (!rows.length) return { items: [], next: null }
  const items = rows.slice(0, pageSize).map(row => ({
    ...metadata(row), segments: [], exercises: [], media: [],
  }))
  const byId = new Map(items.map(item => [item.id, item]))
  const ids = [...byId.keys()]
  if (items.some(row => !validId(kind, row.id) || row.id !== kind + ':' + row.slug ||
      row.kind !== kind || !Number.isInteger(row.sort_order))) throw Error('Invalid item')
  const matches = ids.map(() => '?').join(', ')
  const children = async (name, sql, limit) => {
    const result = await execute(sql + ' LIMIT ' + (limit + 1), ids)
    if (result.length > limit) throw Error('Page too large')
    for (const row of result) byId.get(row.content_id)[name].push(metadata(row))
  }
  await Promise.all([
    children('segments',
      `SELECT content_id, position, text_en, text_vi, speaker, ipa, tip_vi, start_ms, end_ms, metadata
         FROM content_segments WHERE content_id IN (${matches})
         ORDER BY content_id, position`, 384),
    children('exercises',
      `SELECT content_id, position, kind, prompt_en, prompt_vi, metadata
         FROM content_exercises WHERE content_id IN (${matches})
         ORDER BY content_id, position`, 192),
    children('media',
      `SELECT m.content_id, m.role, m.position, a.id, a.kind, a.url, a.mime_type, a.duration_ms
         FROM content_media m JOIN media_assets a ON a.id = m.asset_id
         WHERE m.content_id IN (${matches}) ORDER BY m.content_id, m.role, m.position`, 384),
  ])
  const last = items.at(-1)
  return { items, next: rows.length > pageSize ? last.sort_order + ':' + last.id : null }
}

// A missing line must never shift the IDs that bookmarks/schedules refer to.
function publicPage(kind, page) {
  const items = []
  for (const item of page.items) {
    try {
      if (![item.segments, item.exercises].every(list => list.every((v, i) => v.position === i))) continue
      const exercise = toExercise(item)
      if (!validExercise(kind, exercise)) continue
      const row = { id: item.id, exercise }
      if (kind === 'topic' && item.metadata.roleplayPreset) {
        const { id, title, summary, role, goal } = item.metadata.roleplayPreset
        const prompts = item.exercises.filter(q => q.kind === 'scenario').map(q => q.prompt_en)
        if (prompts.length === 5 && [id, title, summary, role, goal, ...prompts]
            .every(text => typeof text === 'string' && text.trim() && text.length <= 1800))
          row.preset = { id, title, summary, role, goal, prompts }
      }
      if (kind === 'topic') {
        row.examples = item.exercises
          .filter(q => q.kind === 'flashcard' && Number.isInteger(q.metadata.lineIndex) &&
            exercise.lines[q.metadata.lineIndex] && typeof q.prompt_en === 'string')
          .map(q => [q.metadata.lineIndex, q.prompt_en])
      }
      items.push(row)
    } catch {
      // Skip only this malformed exercise; the UI labels local replacements.
    }
  }
  return { kind, items, next: page.next, skipped: page.items.length - items.length }
}

function configuration(value) {
  if (!value || /[\s\\?#]/.test(value)) return null
  try {
    const url = new URL(value)
    const user = decodeURIComponent(url.username)
    if (url.protocol !== 'mysql:' || !/^([a-z0-9-]+\.)+tidbcloud\.com$/i.test(url.hostname) ||
        !/^[a-z0-9_-]+(?:\.[a-z0-9_-]+)*$/i.test(user) || /(^|\.)root$/i.test(user) || !url.password ||
        (url.port && url.port !== '4000') || /[\x00-\x1f\x7f]/.test(decodeURIComponent(url.password)) ||
        !/^\/[a-zA-Z0-9_]{1,64}$/.test(url.pathname) ||
        /^\/(mysql|sys|information_schema|performance_schema|metrics_schema|test)$/i.test(url.pathname)) return null
    return { url: value, catalog: [url.hostname, url.pathname, user].join(':') }
  } catch {
    return null
  }
}

// Limit the decompressed response too: a row count alone does not bound JSON.
async function boundedFetch(input, init, signal) {
  const response = await fetch(input, { ...init, redirect: 'manual', signal })
  if (!response.ok || !response.body) throw Error('Upstream unavailable')
  const chunks = []
  let length = 0
  const reader = response.body.getReader()
  while (true) {
    const { value, done } = await reader.read()
    if (done) break
    length += value.byteLength
    if (length > maxUpstream) {
      await reader.cancel()
      throw Error('Upstream too large')
    }
    chunks.push(value)
  }
  return new Response(new Blob(chunks), { headers: response.headers })
}

let reset = 0
let misses = 0
function limited() {
  const now = Date.now()
  if (now >= reset) {
    reset = now + 60_000
    misses = 0
  }
  return ++misses > 180
}

const error = (status, code) => Response.json({ error: code }, { status, headers })

export async function contentResponse(request, env) {
  const { pathname, searchParams: query } = new URL(request.url)
  if (pathname !== '/__speakly/content') return error(404, 'not_found')
  if (request.method !== 'GET') return error(405, 'read_only')
  if (request.headers.get('sec-fetch-site') === 'cross-site') return error(403, 'same_origin_only')
  const kind = query.get('kind')
  const after = query.get('after') || ''
  try {
    if ([...query].some(([k, v]) => !['kind', 'after'].includes(k) || !v || query.getAll(k).length !== 1))
      throw Error()
    cursor(kind, after)
  } catch {
    return error(400, 'invalid_page')
  }
  const db = configuration(env.TIDB_DATABASE_URL)
  if (!db) return error(503, 'not_configured')
  const key = [db.catalog, kind, after].join('/')
  const hit = cache.get(key)
  if (hit?.expires > Date.now()) return new Response(hit.body, { headers })
  if (limited()) return error(429, 'busy')
  const controller = new AbortController()
  const timeout = setTimeout(() => controller.abort(), 4500)
  try {
    // Each call has its own HTTP handle. Do not share a stateful session
    // across requests or issue overlapping queries on one connection.
    const execute = (sql, params) => connect({
      url: db.url, fetch: (url, init) => boundedFetch(url, init, controller.signal),
    }).execute(sql, params)
    const page = await readContentPage(execute, kind, after)
    const body = JSON.stringify(publicPage(kind, page))
    if (new TextEncoder().encode(body).length > maxResponse) throw Error('Page too large')
    cache.delete(key)
    if (cache.size >= 24) cache.delete(cache.keys().next().value)
    cache.set(key, { body, expires: Date.now() + ttl })
    return new Response(body, { headers })
  } catch {
    return error(controller.signal.aborted ? 504 : 502, 'unavailable')
  } finally {
    clearTimeout(timeout)
    controller.abort()
  }
}
