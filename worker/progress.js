// This handler takes identity *only* from a trusted hosting adapter. Do not
// read a client-provided account ID (including headers) in a standalone worker.
import { connect } from '@tidbcloud/serverless'
import { configuration, boundedFetch } from './tidb.js'
import { progressLimit, validProgress, validRevision } from '../src/progress.js'

const json = (body, status = 200) => Response.json(body, {
  status,
  headers: {
    'Cache-Control': 'private, no-store',
    'Cross-Origin-Resource-Policy': 'same-origin',
    'X-Content-Type-Options': 'nosniff',
  },
})
const fail = (status, error) => json({ error }, status)
const utf8 = new TextEncoder()
const toHex = bytes => Array.from(new Uint8Array(bytes), byte => byte.toString(16).padStart(2, '0')).join('')
const hash = async value => toHex(await crypto.subtle.digest('SHA-256', utf8.encode(value)))

async function readInput(request) {
  if (!request.body || !/^application\/json(?:;|$)/i.test(request.headers.get('Content-Type') || '')) return null
  const reader = request.body.getReader()
  const chunks = []
  let length = 0
  while (true) {
    const { value, done } = await reader.read()
    if (done) break
    length += value.byteLength
    if (length > progressLimit + 256) {
      await reader.cancel()
      return null
    }
    chunks.push(value)
  }
  return JSON.parse(await new Blob(chunks).text())
}

// Bound work per isolate, including on small/free clusters. This complements
// authenticated access; it is not a distributed rate limiter.
let reset = 0, requests = 0
const counts = new Map()
function busy(owner) {
  if (Date.now() >= reset) {
    reset = Date.now() + 60_000
    counts.clear()
    requests = 0
  }
  if (++requests > 300) return true
  counts.set(owner, (counts.get(owner) ?? 0) + 1)
  return counts.get(owner) > 60
}

export async function progressResponse(request, env, authenticatedId) {
  const url = new URL(request.url)
  if (url.pathname !== '/__speakly/progress' || url.search) return fail(404, 'not_found')
  const read = request.method === 'GET'
  if (!read && request.method !== 'PUT') return fail(405, 'not_allowed')
  const origin = request.headers.get('origin')
  if (request.headers.get('x-speakly') !== 'progress' || ((!read || origin) && origin !== url.origin) ||
      (request.headers.has('sec-fetch-site') && request.headers.get('sec-fetch-site') !== 'same-origin'))
    return fail(403, 'same_origin_only')
  const db = configuration(env.TIDB_PROGRESS_DATABASE_URL)
  const catalog = configuration(env.TIDB_DATABASE_URL)
  if (!db || (catalog && db.host === catalog.host && (db.database === catalog.database || db.user === catalog.user)))
    return read ? json({ status: 'disabled' }) : fail(503, 'not_configured')
  if (typeof authenticatedId !== 'string' || !authenticatedId.trim() || authenticatedId.length > 512)
    return read ? json({ status: 'sign-in' }) : fail(401, 'sign_in_required')

  const owner = await hash('speakly:progress:v1:' + authenticatedId)
  if (busy(owner)) return fail(429, 'busy')
  // Scope detects a change of signed-in user since the last read. It does not
  // establish identity and is never used for the SQL owner predicate.
  const scope = await hash('speakly:scope:v1:' + owner)
  let input
  if (!read) {
    input = await readInput(request).catch(() => null)
    if (!input || Object.keys(input).length !== 3 ||
        (input.revision !== null && !validRevision(input.revision)) ||
        !validProgress(input.data)) return fail(400, 'invalid_snapshot')
    if (input.scope !== scope) return fail(409, 'account_changed')
  }

  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), 5000)
  try {
    const conn = connect({ url: db.url, fetch: (target, init) => boundedFetch(target, init, controller.signal) })
    if (read) {
      const [row] = await conn.execute(
        'SELECT revision, snapshot FROM learner_progress WHERE owner_hash = ? LIMIT 1', [owner],
      )
      if (!row) return json({ scope, revision: null, data: null })
      const data = typeof row.snapshot === 'string' ? JSON.parse(row.snapshot) : row.snapshot
      if (!validRevision(row.revision) || !validProgress(data)) throw Error('invalid stored snapshot')
      return json({ scope, revision: row.revision, data })
    }
    // Atomic compare-and-swap. INSERT IGNORE never replaces an existing row;
    // UPDATE cannot turn a stale tab into a silent last writer.
    const revision = crypto.randomUUID()
    const snapshot = utf8.encode(JSON.stringify(input.data))
    const result = input.revision === null
      ? await conn.execute(
        'INSERT IGNORE INTO learner_progress (owner_hash, revision, snapshot) VALUES (?, ?, CONVERT(? USING utf8mb4))',
        [owner, revision, snapshot], { fullResult: true })
      : await conn.execute(
        'UPDATE learner_progress SET revision = ?, snapshot = CONVERT(? USING utf8mb4) WHERE owner_hash = ? AND revision = ?',
        [revision, snapshot, owner, input.revision], { fullResult: true })
    if (result.rowsAffected === 0 || result.rowsAffected === '0') return fail(409, 'revision_changed')
    if (result.rowsAffected !== 1 && result.rowsAffected !== '1') throw Error('unknown result')
    return json({ scope, revision })
  } catch {
    return fail(controller.signal.aborted ? 504 : 502, 'unavailable')
  } finally {
    clearTimeout(timer)
    controller.abort()
  }
}
